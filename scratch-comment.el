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

(defconst scratch-comment--first-prefix ";;=> ")
(defconst scratch-comment--continuation-prefix ";;   ")

(defun scratch-comment--goto-sexp-end ()
  "Move back over whitespace and comments to the expression to evaluate."
  (let ((syntax (syntax-ppss)))
    (when (nth 4 syntax)
      (goto-char (nth 8 syntax))))
  (forward-comment (- (buffer-size))))

(defun scratch-comment--eval-with-debug (fn)
  "Call FN with `eval-expression-debug-on-error' handling."
  (cond
   ((null eval-expression-debug-on-error)
    (funcall fn))
   ((and (fboundp 'handler-bind-1)
         (fboundp 'eval-expression--debug))
    (handler-bind-1 fn '(error) #'eval-expression--debug))
   (t
    (let* ((sentinel (make-symbol "t"))
           (new-debug-on-error sentinel))
      (unwind-protect
          (let ((debug-on-error sentinel))
            (unwind-protect
                (funcall fn)
              (setq new-debug-on-error debug-on-error)))
        (unless (eq new-debug-on-error sentinel)
          (setq debug-on-error new-debug-on-error)))))))

(defun scratch-comment--eval-output (unlimited)
  "Evaluate the sexp before point and return its output and value as a string.
When UNLIMITED is non-nil, print the value without length or depth limits."
  ;; Unlike 'eval-print-last-sexp', keep the final value on its own
  ;; line even if the evaluated code did not end its output with a newline.
  (let ((source (current-buffer)))
    (with-temp-buffer
      (let* ((standard-output (current-buffer))
             (value (with-current-buffer source
                      (scratch-comment--eval-with-debug
                       (lambda ()
                         (eval (eval-sexp-add-defvars (elisp--preceding-sexp))
                               lexical-binding))))))
        (goto-char (point-max))
        (unless (bolp)
          (insert "\n"))
        (with-current-buffer source
          (let ((print-length (unless unlimited eval-expression-print-length))
                (print-level (unless unlimited eval-expression-print-level)))
            (prin1 value standard-output)))
        (buffer-substring-no-properties (point-min) (point-max))))))

(defun scratch-comment--goto-result-line ()
  "Go to the line below the expression at point, if it exists.
Return non-nil if that line exists, or leave point at the insertion site."
  (skip-chars-forward " \t")
  (when (looking-at-p ";")
    (end-of-line))
  (when (eq (char-after) ?\n)
    (forward-char)
    t))

(defun scratch-comment--result-end ()
  "Return the end of a result block starting at point, or nil.
The block may be indented, but every line needs the same indentation.
Blank output lines may have lost their trailing spaces."
  (when (looking-at (concat "\\([ \t]*\\)"
                            (regexp-quote
                             (substring scratch-comment--first-prefix 0 -1))
                            "\\(?: \\|$\\)"))
    (let ((continuation (concat (regexp-quote (match-string 1))
                                ";;\\(?:\\("
                                (regexp-quote
                                 (substring scratch-comment--continuation-prefix 2))
                                "\\)\\|$\\)"))
          end)
      (save-excursion
        (forward-line 1)
        (setq end (point))
        ;; A bare ";;" belongs to the block only if a prefixed line follows.
        (while (looking-at continuation)
          (forward-line 1)
          (when (match-beginning 1)
            (setq end (point)))))
      end)))

(defun scratch-comment--insert-output (output)
  "Insert OUTPUT after the expression at point, replacing its result."
  (unless (scratch-comment--goto-result-line)
    (insert "\n"))
  (let ((end (scratch-comment--result-end))
        (lines (split-string output "\n" nil)))
    (when end
      (delete-region (point) end))
    (insert (mapconcat #'identity
                       (cons (concat scratch-comment--first-prefix (car lines))
                             (mapcar (lambda (line)
                                       (concat scratch-comment--continuation-prefix
                                               line))
                                     (cdr lines)))
                       "\n")
            "\n")))

;;;###autoload
(defun scratch-comment-eval-sexp (&optional prefix)
  "Evaluate the preceding sexp and insert its output and value as comments.
Replace an adjacent result comment and leave point on the following line.
With a zero PREFIX argument (\\[universal-argument] 0), print the return
value without length or depth limits.
When evaluation signals an error, leave the existing result in place."
  (interactive "P")
  (barf-if-buffer-read-only)
  (let ((end (make-marker))
        output)
    (unwind-protect
        (progn
          (save-excursion
            (save-restriction
              (scratch-comment--goto-sexp-end)
              (set-marker end (point))
              (setq output
                    (scratch-comment--eval-output
                     (zerop (prefix-numeric-value prefix))))))
          ;; Preserve the caller's point if replacing the output fails.
          ;; Bind the new point explicitly because `atomic-change-group'
          ;; returned t instead of the body value on Emacs 26.
          (let (next-point)
            (save-excursion
              (atomic-change-group
                (goto-char end)
                (scratch-comment--insert-output output)
                (setq next-point (point))))
            (goto-char next-point)))
      (set-marker end nil))))

;;;###autoload
(defun scratch-comment-copy-result ()
  "Copy the preceding expression's result to the kill ring as plain text.
Point can be after the expression, in its result, or just below it.
Do not evaluate the expression or change the buffer."
  (interactive)
  (let ((output
         (save-excursion
           (scratch-comment--goto-sexp-end)
           (let ((end (and (scratch-comment--goto-result-line)
                           (scratch-comment--result-end)))
                 (prefix scratch-comment--first-prefix)
                 lines)
             (unless end
               (user-error "No scratch-comment result after the expression"))
             (while (< (point) end)
               (skip-chars-forward " \t")
               (push (buffer-substring-no-properties
                      (min (line-end-position) (+ (point) (length prefix)))
                      (line-end-position))
                     lines)
               (setq prefix scratch-comment--continuation-prefix)
               (forward-line 1))
             (mapconcat #'identity (nreverse lines) "\n")))))
    (kill-new output)
    (when (called-interactively-p 'interactive)
      (message "Copied scratch result"))))

(provide 'scratch-comment)

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; scratch-comment.el ends here
