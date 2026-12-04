;;; scratch-comment-tests.el --- Test definitions for scratch-comment  -*- lexical-binding: t; -*-

;; Copyright (C) 2019  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; URL: https://github.com/conao3/scratch-comment.el

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <http://www.gnu.org/licenses/>.

;;; Commentary:

;; Test definitions for `scratch-comment'.


;;; Code:

(require 'cort)
(require 'scratch-comment)


(defun scratch-comment-test-evaluate (source)
  "Evaluate SOURCE in a temporary Lisp interaction buffer."
  (with-temp-buffer
    (lisp-interaction-mode)
    (setq-local lexical-binding t)
    (insert source)
    (scratch-comment-eval-sexp)
    (buffer-string)))

(cort-deftest scratch-comment-output
  '((:equal (scratch-comment-test-evaluate "(+ 1 2)")
            "(+ 1 2)\n;;=> 3\n")
    (:equal (scratch-comment-test-evaluate "(progn (princ \"hello\\nworld\") t)")
            "(progn (princ \"hello\\nworld\") t)\n;;=> hello\n;;   world\n;;   t\n")
    (:equal (scratch-comment-test-evaluate "(progn (print 'hello) t)")
            "(progn (print 'hello) t)\n;;=> \n;;   hello\n;;   t\n")
    (:equal (scratch-comment-test-evaluate "(progn (princ \"one\\n\\n\") \"two\")")
            "(progn (princ \"one\\n\\n\") \"two\")\n;;=> one\n;;   \n;;   \"two\"\n")
    (:equal (scratch-comment-test-evaluate
             "(let ((x 42)) (funcall (lambda () x)))")
            "(let ((x 42)) (funcall (lambda () x)))\n;;=> 42\n")
    (:equal (with-temp-buffer
              (lisp-interaction-mode)
              (setq-local eval-expression-print-length 2)
              (insert "'(1 2 3)")
              (scratch-comment-eval-sexp)
              (buffer-string))
            "'(1 2 3)\n;;=> (1 2 ...)\n")
    (:equal (scratch-comment-test-evaluate
             "(with-temp-buffer (princ \"there\") 42)")
            "(with-temp-buffer (princ \"there\") 42)\n;;=> there\n;;   42\n")))

(cort-deftest scratch-comment-replace-output
  '((:equal
     (with-temp-buffer
       (lisp-interaction-mode)
       (insert "(+ 1 2) ; keep\n;;=> stale\n;;   old line\n;; keep too\n(+ 5 6)")
       (goto-char (point-min))
       (forward-sexp)
       (scratch-comment-eval-sexp)
       (scratch-comment-eval-sexp)
       (list (buffer-string) (current-column) (looking-at-p ";; keep too")))
     '("(+ 1 2) ; keep\n;;=> 3\n;; keep too\n(+ 5 6)" 0 t))
    (:equal
     (with-temp-buffer
       (lisp-interaction-mode)
       (insert "(+ 1 2)\n;;=> stale\n;;   old line")
       (scratch-comment-eval-sexp)
       (scratch-comment-eval-sexp)
       (list (buffer-string) (eobp)))
     '("(+ 1 2)\n;;=> 3\n" t))
    (:equal
     (with-temp-buffer
       (lisp-interaction-mode)
       (insert "(+ 1 2)\n(+ 5 6)")
       (goto-char (point-min))
       (forward-sexp)
       (scratch-comment-eval-sexp)
       (list (buffer-string) (looking-at-p (regexp-quote "(+ 5 6)"))))
     '("(+ 1 2)\n;;=> 3\n(+ 5 6)" t))))

(cort-deftest scratch-comment-errors
  '((:equal
     (with-temp-buffer
       (lisp-interaction-mode)
       (insert "(progn (princ \"partial\") (error \"failure\"))\n;;=> previous\n")
       (let ((before (buffer-string))
             (position (point))
             (eval-expression-debug-on-error nil))
         (condition-case err
             (scratch-comment-eval-sexp)
           (error
            (list (error-message-string err)
                  (equal before (buffer-string))
                  (= position (point)))))))
     '("failure" t t))))

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; scratch-comment-tests.el ends here
