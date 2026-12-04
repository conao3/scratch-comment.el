;;; scratch-comment.el --- Comment on Elisp results  -*- lexical-binding: t; -*-

;; Copyright (C) 2020  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; Version: 1.0.1
;; Keywords: convenience
;; Package-Requires: ((emacs "26.1"))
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

;; Insert Elisp result as comment in scratch buffer.

;; To use this package, just bind `scratch-comment-eval-sexp'

;;   (define-key lisp-interaction-mode-map "\C-j" 'scratch-comment-eval-sexp)

;; To restore,

;;   (define-key lisp-interaction-mode-map "\C-j" 'eval-print-last-sexp)


;;; Code:

(defgroup scratch-comment nil
  "Insert Elisp result as comment in scratch buffer."
  :prefix "scratch-comment-"
  :group 'tools
  :link '(url-link :tag "Github" "https://github.com/conao3/scratch-comment.el"))


;;; Functions

(defun scratch-comment--eval-output ()
  "Evaluate the sexp before point and return its output as a string."
  (let ((source (current-buffer)))
    (with-temp-buffer
      (let* ((standard-output (current-buffer))
             (value (with-current-buffer source
                      (let ((debug-on-error (or eval-expression-debug-on-error
                                                debug-on-error)))
                        (eval (eval-sexp-add-defvars (elisp--preceding-sexp))
                              lexical-binding)))))
        (goto-char (point-max))
        (unless (bolp)
          (insert "\n"))
        (with-current-buffer source
          (let ((print-length eval-expression-print-length)
                (print-level eval-expression-print-level))
            (prin1 value standard-output)))
        (buffer-substring-no-properties (point-min) (point-max))))))

(defun scratch-comment--insert-output (output)
  "Insert OUTPUT after the expression at point, replacing its result."
  (skip-chars-forward " \t")
  (when (looking-at-p ";")
    (end-of-line))
  (if (eq (char-after) ?\n)
      (forward-char)
    (insert "\n"))
  (when (looking-at-p ";;=>\\(?: \\|$\\)")
    (let ((start (point)))
      (forward-line 1)
      (while (looking-at-p ";;   ")
        (forward-line 1))
      (delete-region start (point))))
  (let ((lines (split-string output "\n")))
    (insert ";;=> " (car lines) "\n")
    (dolist (line (cdr lines))
      (insert ";;   " line "\n"))))

;;;###autoload
(defun scratch-comment-eval-sexp ()
  "Evaluate the preceding sexp and insert its output and value as comments.
Replace an adjacent result comment and leave point on the following line.
When evaluation signals an error, leave the existing result in place."
  (interactive)
  (let ((end (make-marker))
        output)
    (unwind-protect
        (progn
          (save-excursion
            (save-restriction
              (let ((syntax (syntax-ppss)))
                (when (nth 4 syntax)
                  (goto-char (nth 8 syntax))))
              (forward-comment (- (buffer-size)))
              (set-marker end (point))
              (setq output (scratch-comment--eval-output))))
          (atomic-change-group
            (goto-char end)
            (scratch-comment--insert-output output)))
      (set-marker end nil))))

(provide 'scratch-comment)

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; scratch-comment.el ends here
