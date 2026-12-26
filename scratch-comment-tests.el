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

(require 'ert)
(require 'scratch-comment)

(defmacro scratch-comment-test-with-buffer (source &rest body)
  "Insert SOURCE in a Lisp interaction buffer, then run BODY at the end."
  (declare (indent 1))
  (list 'with-temp-buffer
        '(lisp-interaction-mode)
        '(setq-local lexical-binding t)
        (list 'insert source)
        (cons 'progn body)))

(ert-deftest scratch-comment-insert-result ()
  (scratch-comment-test-with-buffer "(+ 1 2)"
    (scratch-comment-eval-sexp)
    (should (equal (buffer-string) "(+ 1 2)\n;;=> 3\n"))
    (should (eobp))))

(ert-deftest scratch-comment-insert-and-refresh-with-following-code ()
  (scratch-comment-test-with-buffer "(+ 1 2) ; keep\n(+ 5 6)"
    (goto-char (point-min))
    (forward-sexp)
    (scratch-comment-eval-sexp)
    (scratch-comment-eval-sexp)
    (should (equal (buffer-string) "(+ 1 2) ; keep\n;;=> 3\n(+ 5 6)"))
    (should (looking-at-p (regexp-quote "(+ 5 6)")))))

(ert-deftest scratch-comment-preserve-following-comment ()
  (scratch-comment-test-with-buffer "(+ 1 2)\n;;=> stale\n;;   old line\n;; keep"
    (goto-char (point-min))
    (forward-line 2)
    (forward-char 6)
    (scratch-comment-eval-sexp)
    (should (equal (buffer-string) "(+ 1 2)\n;;=> 3\n;; keep"))
    (should (looking-at-p ";; keep"))))

(ert-deftest scratch-comment-replace-result-without-final-newline ()
  (scratch-comment-test-with-buffer "(+ 1 2)\n;;=> stale\n;;   old line"
    (scratch-comment-eval-sexp)
    (should (equal (buffer-string) "(+ 1 2)\n;;=> 3\n"))
    (should (eobp))))

(ert-deftest scratch-comment-multiline-output ()
  (dolist (case '(("(progn (princ \"hello\\nworld\") t)"
                   ";;=> hello\n;;   world\n;;   t\n")
                  ("(progn (princ \"hello\\nworld\\n\") t)"
                   ";;=> hello\n;;   world\n;;   t\n")
                  ("(progn (princ \"one\\n\\n\") \"two\")"
                   ";;=> one\n;;   \n;;   \"two\"\n")
                  ("(progn (print 'hello) t)"
                   ";;=> \n;;   hello\n;;   t\n")
                  ("(with-temp-buffer (princ \"there\") 42)"
                   ";;=> there\n;;   42\n")))
    (scratch-comment-test-with-buffer (car case)
      (scratch-comment-eval-sexp)
      (should (equal (buffer-string) (concat (car case) "\n" (cadr case)))))))

(ert-deftest scratch-comment-respects-lexical-binding-and-source-buffer ()
  (scratch-comment-test-with-buffer
      "(format \"%s:%s\" (funcall (let ((x 42)) (lambda () x))) (buffer-name))"
    ;; Use a source-local value to distinguish the source from the output buffer.
    (let ((name (buffer-name)))
      (scratch-comment-eval-sexp)
      (forward-line -1)
      (should (looking-at-p (regexp-quote (format ";;=> \"42:%s\"" name)))))))

(ert-deftest scratch-comment-bypasses-length-limit-with-zero-prefix ()
  (scratch-comment-test-with-buffer "(number-sequence 1 100)"
    (setq-local eval-expression-print-length 2)
    (scratch-comment-eval-sexp)
    (should (equal (buffer-string) "(number-sequence 1 100)\n;;=> (1 2 ...)\n"))
    (let ((current-prefix-arg 0))
      (call-interactively #'scratch-comment-eval-sexp))
    (let ((print-length nil)
          (print-level nil))
      (should (equal (buffer-string)
                     (format "(number-sequence 1 100)\n;;=> %S\n"
                             (number-sequence 1 100)))))))

(ert-deftest scratch-comment-bypasses-depth-limit-with-zero-prefix ()
  (scratch-comment-test-with-buffer "'(1 (2 (3 4)))"
    (setq-local eval-expression-print-level 1)
    (scratch-comment-eval-sexp)
    (should (equal (buffer-string) "'(1 (2 (3 4)))\n;;=> (1 ...)\n"))
    (scratch-comment-eval-sexp 0)
    (should (equal (buffer-string) "'(1 (2 (3 4)))\n;;=> (1 (2 (3 4)))\n"))))

(ert-deftest scratch-comment-error-keeps-result-and-point ()
  (scratch-comment-test-with-buffer
      "(progn (princ \"partial\") (error \"failure\"))\n;;=> previous\n"
    (let ((before (buffer-string))
          (position (point))
          (eval-expression-debug-on-error nil))
      (should-error (scratch-comment-eval-sexp) :type 'error)
      (should (equal before (buffer-string)))
      (should (= position (point))))))

(ert-deftest scratch-comment-eval-without-fake-value-variable ()
  (let* ((sym 'elisp--eval-last-sexp-fake-value)
         (had-var (boundp sym))
         (saved (when had-var (symbol-value sym))))
    (unwind-protect
        (progn
          (makunbound sym)
          (let ((eval-expression-debug-on-error t))
            (scratch-comment-test-with-buffer "(+ 1 2)"
              (scratch-comment-eval-sexp)
              (should (equal (buffer-string) "(+ 1 2)\n;;=> 3\n")))))
      (when had-var
        (set sym saved)))))

(ert-deftest scratch-comment-preserves-debug-on-error-mutations ()
  (dolist (eval-debug '(t nil))
    (let ((eval-expression-debug-on-error eval-debug)
          (debug-on-error nil))
      (scratch-comment-test-with-buffer "(setq debug-on-error t)"
        (scratch-comment-eval-sexp)
        (should (equal (buffer-string) "(setq debug-on-error t)\n;;=> t\n")))
      (should (eq debug-on-error t)))
    (let ((eval-expression-debug-on-error eval-debug)
          (debug-on-error t))
      (scratch-comment-test-with-buffer "(setq debug-on-error nil)"
        (scratch-comment-eval-sexp)
        (should (equal (buffer-string) "(setq debug-on-error nil)\n;;=> nil\n")))
      (should (eq debug-on-error nil)))
    (let ((eval-expression-debug-on-error eval-debug)
          (debug-on-error '(void-variable)))
      (scratch-comment-test-with-buffer "(+ 1 2)"
        (scratch-comment-eval-sexp)
        (should (equal (buffer-string) "(+ 1 2)\n;;=> 3\n")))
      (should (equal debug-on-error '(void-variable)))))
  (let ((eval-expression-debug-on-error nil)
        (debug-on-error nil))
    (scratch-comment-test-with-buffer "(toggle-debug-on-error)"
      (scratch-comment-eval-sexp))
    (should (eq debug-on-error t))
    (scratch-comment-test-with-buffer "(toggle-debug-on-error)"
      (scratch-comment-eval-sexp))
    (should (eq debug-on-error nil)))
  (when (and (fboundp 'handler-bind-1)
             (fboundp 'eval-expression--debug))
    (let ((eval-expression-debug-on-error t)
          (debug-on-error nil))
      (scratch-comment-test-with-buffer "debug-on-error"
        (scratch-comment-eval-sexp)
        (should (equal (buffer-string) "debug-on-error\n;;=> nil\n")))
      (scratch-comment-test-with-buffer "(toggle-debug-on-error)"
        (scratch-comment-eval-sexp))
      (should (eq debug-on-error t))
      (scratch-comment-test-with-buffer "(toggle-debug-on-error)"
        (scratch-comment-eval-sexp))
      (should (eq debug-on-error nil)))))

(ert-deftest scratch-comment-preserves-debug-on-error-mutation-before-error ()
  (let ((eval-expression-debug-on-error t)
        (debug-on-error nil)
        (debugger (lambda (&rest _) nil)))
    (scratch-comment-test-with-buffer
        "(progn (setq debug-on-error t) (error \"failure\"))\n;;=> previous\n"
      (let ((before (buffer-string))
            (position (point)))
        (should-error (scratch-comment-eval-sexp) :type 'error)
        (should (equal before (buffer-string)))
        (should (= position (point)))))
    (should (eq debug-on-error t))))

(ert-deftest scratch-comment-debug-on-error-invokes-debugger ()
  (when (and (fboundp 'handler-bind-1)
             (fboundp 'eval-expression--debug))
    (let* ((calls nil)
           (debugger (lambda (&rest args)
                       (push args calls)
                       nil))
           (eval-expression-debug-on-error t)
           (debug-on-error nil))
      (scratch-comment-test-with-buffer
          "(error \"boom\")\n;;=> previous\n"
        (let ((before (buffer-string))
              (position (point)))
          (should-error (scratch-comment-eval-sexp) :type 'error)
          (should (equal before (buffer-string)))
          (should (= position (point)))))
      (should (= (length calls) 1))
      (should (eq (nth 0 (car calls)) 'error))
      (should (equal (nth 1 (car calls)) '(error "boom")))
      (setq calls nil)
      (scratch-comment-test-with-buffer
          "(condition-case nil (error \"caught\") (error 'recovered))"
        (scratch-comment-eval-sexp)
        (should (equal (buffer-string)
                       "(condition-case nil (error \"caught\") (error 'recovered))\n;;=> recovered\n")))
      (should (null calls)))
    (let* ((calls nil)
           (debugger (lambda (&rest args)
                       (push args calls)
                       (throw 'debugger-quit 'aborted)))
           (eval-expression-debug-on-error t)
           (debug-on-error nil))
      (scratch-comment-test-with-buffer
          "(error \"boom\")\n;;=> previous\n"
        (let ((before (buffer-string))
              (position (point)))
          (should (eq (catch 'debugger-quit
                        (scratch-comment-eval-sexp))
                      'aborted))
          (should (equal before (buffer-string)))
          (should (= position (point)))))
      (should (= (length calls) 1)))
    (let* ((calls nil)
           (debugger (lambda (&rest args)
                       (push args calls)
                       nil))
           (eval-expression-debug-on-error nil)
           (debug-on-error nil))
      (scratch-comment-test-with-buffer "(error \"boom\")\n;;=> previous\n"
        (should-error (scratch-comment-eval-sexp) :type 'error))
      (should (null calls)))))

(ert-deftest scratch-comment-read-only-buffer-is-not-evaluated ()
  (scratch-comment-test-with-buffer "(setq-local fill-column 1234)"
    (setq-local fill-column 72)
    (setq buffer-read-only t)
    (should-error (scratch-comment-eval-sexp) :type 'buffer-read-only)
    (should (= fill-column 72))))

(ert-deftest scratch-comment-failed-replacement-keeps-result-and-point ()
  (scratch-comment-test-with-buffer "(+ 1 2)\n;;=> previous\n"
    (save-excursion
      (goto-char (point-min))
      (forward-line 1)
      (add-text-properties (point) (point-max) '(read-only t)))
    (let ((before (buffer-string))
          (position (point)))
      (should-error (scratch-comment-eval-sexp) :type 'text-read-only)
      (should (equal-including-properties before (buffer-string)))
      (should (= position (point))))))

(ert-deftest scratch-comment-failed-insertion-restores-deleted-result ()
  (scratch-comment-test-with-buffer "(+ 1 2)\n;;=> previous\n"
    (let ((before (buffer-string))
          (position (point))
          deleted)
      (add-hook 'before-change-functions
                (lambda (beg end)
                  (if (= beg end)
                      (when deleted
                        (setq deleted nil)
                        (error "Insertion failed"))
                    (setq deleted t)))
                nil t)
      (should-error (scratch-comment-eval-sexp) :type 'error)
      (should (equal before (buffer-string)))
      (should (= position (point))))))

(ert-deftest scratch-comment-stripped-result ()
  (dolist (case '((";;=>\n;;   two\n" "\ntwo")
                  (";;=> one\n;;\n;;\n;;   two\n" "one\n\n\ntwo")
                  ;; A bare comment after the result is not part of it.
                  (";;=> one\n" "one" ";;\n;; keep")
                  (";;=> one\n;;   two\n" "one\ntwo" ";;")))
    (let ((rest (or (nth 2 case) "")))
      (scratch-comment-test-with-buffer
          (concat "(+ 1 2)\n" (car case) rest)
        (goto-char (point-min))
        (forward-sexp)
        (let (kill-ring kill-ring-yank-pointer interprogram-cut-function)
          (scratch-comment-copy-result)
          (should (equal (car kill-ring) (cadr case))))
        (scratch-comment-eval-sexp)
        (should (equal (buffer-string)
                       (concat "(+ 1 2)\n;;=> 3\n" rest)))))))

(ert-deftest scratch-comment-indented-result ()
  (scratch-comment-test-with-buffer
      "(progn\n  (+ 1 2)\n  ;;=> one\n  ;;\n  ;;    two\n;;   keep\n  )"
    (goto-char (point-min))
    (search-forward "(+ 1 2)")
    (let (kill-ring kill-ring-yank-pointer interprogram-cut-function)
      (scratch-comment-copy-result)
      (should (equal (car kill-ring) "one\n\n two")))
    (scratch-comment-eval-sexp)
    (should (equal (buffer-string)
                   "(progn\n  (+ 1 2)\n;;=> 3\n;;   keep\n  )"))))

(ert-deftest scratch-comment-copy-result-without-reevaluation ()
  (scratch-comment-test-with-buffer
      "(error \"do not evaluate\")\n;;=>  one\n;;   \n;;   two\n;; keep"
    (let (kill-ring kill-ring-yank-pointer interprogram-cut-function)
      (goto-char (point-min))
      (forward-line 2)
      (forward-char 1)
      (let ((before (buffer-string))
            (position (point)))
        (scratch-comment-copy-result)
        (should (equal (car kill-ring) " one\n\ntwo"))
        (should (equal before (buffer-string)))
        (should (= position (point)))))))

(ert-deftest scratch-comment-copy-result-missing ()
  (scratch-comment-test-with-buffer "(+ 1 2)\n;;=> not an adjacent result\n"
    (goto-char (point-min))
    (end-of-line)
    (insert "\n;; ordinary comment")
    (let ((kill-ring '("keep"))
          interprogram-cut-function)
      (should-error (scratch-comment-copy-result) :type 'user-error)
      (should (equal kill-ring '("keep"))))))

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; scratch-comment-tests.el ends here
