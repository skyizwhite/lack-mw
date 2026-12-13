(defpackage #:lack-mw/combine
  (:use #:cl)
  (:import-from #:alexandria)
  (:import-from #:cl-ppcre)
  (:export #:mw-some
           #:mw-every
           #:mw-only
           #:mw-except
           #:mw-condition
           #:unmet-condition))
(in-package #:lack-mw/combine)

(define-condition unmet-condition (error)
  ()
  (:report "Unmet condition"))

(defun mw-condition (predicate)
  "Turn PREDICATE (a function of ENV) into a middleware that calls the wrapped
app when PREDICATE returns true, and signals UNMET-CONDITION otherwise."
  (lambda (app)
    (lambda (env)
      (if (funcall predicate env)
          (funcall app env)
          (error 'unmet-condition)))))

(defun mw-every (&rest middlewares)
  "Compose MIDDLEWARES into one middleware; the first one is the outermost."
  (lambda (app)
    (reduce #'funcall middlewares :from-end t :initial-value app)))

(defun mw-some (&rest middlewares)
  "Return a middleware that tries MIDDLEWARES in order and uses the first one
that passes, i.e. calls the wrapped app. A middleware fails when it returns
without calling the app, or signals an error before calling it; the next one
is then tried. The last middleware's outcome (response or error) is final."
  (lambda (app)
    (let* ((flag (gensym "NEXT-CALLED"))
           (tracked-app (lambda (env)
                          (setf (symbol-value flag) t)
                          (funcall app env)))
           (wrapped (mapcar (lambda (mw) (funcall mw tracked-app)) middlewares)))
      (lambda (env)
        (progv (list flag) (list nil)
          (loop for (handler . rest) on wrapped
                do (setf (symbol-value flag) nil)
                   (if (null rest)
                       (return (funcall handler env))
                       (let ((res (block attempt
                                    (handler-bind
                                        ((error (lambda (e)
                                                  (declare (ignore e))
                                                  (unless (symbol-value flag)
                                                    (return-from attempt '%failed)))))
                                      (let ((res (funcall handler env)))
                                        (if (symbol-value flag) res '%failed))))))
                         (unless (eq res '%failed)
                           (return res))))
                finally (return (funcall app env))))))))

(alexandria:define-constant +param-segment-regex+
  "^:[A-Za-z0-9_-]+(?:\\{(.+)\\})?(\\?)?$"
  :test #'string=)

(defun segment-regex (segment)
  (flet ((literal (str)
           (format nil "~{~a~^.*~}"
                   (mapcar #'ppcre:quote-meta-chars
                           (ppcre:split "\\*" str :limit most-positive-fixnum)))))
    (multiple-value-bind (match groups)
        (ppcre:scan-to-strings +param-segment-regex+ segment)
      (if match
          (let ((re (if (aref groups 0) (format nil "(?:~a)" (aref groups 0)) "[^/]+")))
            (if (aref groups 1)
                (format nil "(?:/~a)?" re)
                (format nil "/~a" re)))
          (format nil "/~a" (literal segment))))))

(defun path-pattern-scanner (pattern)
  (if (string= pattern "*")
      (ppcre:create-scanner "")
      (let* ((tail-wildcard (and (> (length pattern) 1)
                                 (string= "/*" pattern :start2 (- (length pattern) 2))))
             (body (if tail-wildcard (subseq pattern 0 (- (length pattern) 2)) pattern))
             (segments (rest (ppcre:split "/" body :limit most-positive-fixnum))))
        (ppcre:create-scanner
         (format nil "^(?:~:[~;/~]~{~a~}~:[~;|/~])~:[~;(?:/.*)?~]$"
                 (and (null segments) (not tail-wildcard))
                 (mapcar #'segment-regex segments)
                 (and segments
                      (every (lambda (segment) (ppcre:scan "^:.*\\?$" segment)) segments))
                 tail-wildcard)))))

(defun balanced-braces-p (regex)
  (loop with depth = 0
        with in-class = nil
        with i = 0
        while (< i (length regex))
        do (let ((char (char regex i)))
             (cond ((char= char #\\) (incf i))
                   (in-class (when (char= char #\]) (setf in-class nil)))
                   ((char= char #\[) (setf in-class t))
                   ((char= char #\{) (incf depth))
                   ((char= char #\}) (when (minusp (decf depth)) (return nil)))))
           (incf i)
        finally (return (zerop depth))))

(defun valid-param-segment-p (segment)
  (multiple-value-bind (match groups) (ppcre:scan-to-strings +param-segment-regex+ segment)
    (and match
         (or (null (aref groups 0))
             (balanced-braces-p (aref groups 0))))))

(defun check-path-pattern (pattern)
  (unless (or (string= pattern "*")
              (alexandria:starts-with-subseq "/" pattern))
    (error "Invalid path pattern (must start with /): ~s" pattern))
  (dolist (segment (ppcre:split "/" pattern))
    (when (and (alexandria:starts-with-subseq ":" segment)
               (not (valid-param-segment-p segment)))
      (error "Invalid path pattern (bad parameter segment ~s; a {regex} must not contain /): ~s"
             segment pattern))))

(defun condition->predicate (condition)
  (typecase condition
    (string
     (check-path-pattern condition)
     (let ((scanner (path-pattern-scanner condition)))
       (lambda (env) (ppcre:scan scanner (or (getf env :path-info) "")))))
    (function condition)
    (symbol
     (when (or (keywordp condition)
               (member condition '(t nil))
               (macro-function condition)
               (special-operator-p condition))
       (error "Invalid condition: ~s" condition))
     (unless (fboundp condition)
       (warn "Condition ~s is not a defined function yet" condition))
     (lambda (env) (funcall condition env)))
    (otherwise (error "Invalid condition: ~s" condition))))

(defun conditional-middleware (condition middlewares apply-on-match)
  (when (null condition)
    (error "Empty condition: give a path pattern, a predicate or a non-empty list of them"))
  (let ((conditions (if (listp condition) condition (list condition))))
    (unless (alexandria:proper-list-p conditions)
      (error "Invalid condition: ~s" condition))
    (let ((predicates (mapcar #'condition->predicate conditions))
          (composed (apply #'mw-every middlewares)))
      (lambda (app)
        (let ((wrapped (funcall composed app)))
          (lambda (env)
            (if (eq (and (some (lambda (p) (funcall p env)) predicates) t)
                    apply-on-match)
                (funcall wrapped env)
                (funcall app env))))))))

(defun mw-only (condition &rest middlewares)
  "Apply MIDDLEWARES (composed like MW-EVERY) only when CONDITION matches.
CONDITION is a path pattern, a predicate on ENV, or a non-empty list of them."
  (conditional-middleware condition middlewares t))

(defun mw-except (condition &rest middlewares)
  "Apply MIDDLEWARES (composed like MW-EVERY) unless CONDITION matches.
CONDITION is a path pattern, a predicate on ENV, or a non-empty list of them."
  (conditional-middleware condition middlewares nil))
