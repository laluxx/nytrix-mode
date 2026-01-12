;;; nytrix-mode.el --- Major mode for Nytrix programming language -*- lexical-binding: t; -*-

;; Copyright (C) 2025 Free Software Foundation, Inc.

;; Author: Laluxx
;; Maintainer: Laluxx
;; Version: 0.1.0
;; Package-Requires: ((emacs "25.1"))
;; Keywords: languages
;; URL: https://github.com/laluxx/nytrix-mode

;; This file is not part of GNU Emacs.

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; This package provides a major mode for editing the Nytrix programming language.
;; Nytrix is a compact, predictable programming language with minimal
;; runtime and a comprehensive standard library.

;; Features:
;; - Font lock
;; - Indentation
;; - Imenu integration for navigation with Marginalia annotations
;; - Electric pair mode support
;; - Automatic header statistics update

;;; TODO: [2/6]
;; - [ ] `lsp' backend
;; - [ ] Compile using `compilation-mode'
;; - [ ] Test using    `compilation-mode'
;; - [ ] Correct indentation
;; - [X] `xref' backend
;; - [X] First line of Docstring annotation for functions in `imenu'

;;; Code:

(require 'syntax)
(require 'font-lock)

(defgroup nytrix nil
  "Major mode for editing Nytrix code."
  :prefix "nytrix-"
  :group 'languages)

(defcustom nytrix-indent-offset 4
  "Number of spaces for each indentation step in Nytrix mode."
  :type 'integer
  :safe 'integerp
  :group 'nytrix)

(defcustom nytrix-interpreter "nytrix"
  "Path to the Nytrix interpreter."
  :type 'string
  :group 'nytrix)

;;; Syntax table

(defvar nytrix-mode-syntax-table
  (let ((st (make-syntax-table)))
    ;; Operators
    (modify-syntax-entry ?+ "." st)
    (modify-syntax-entry ?- "." st)
    (modify-syntax-entry ?/ "." st)
    (modify-syntax-entry ?% "." st)
    (modify-syntax-entry ?< "." st)
    (modify-syntax-entry ?> "." st)
    (modify-syntax-entry ?& "." st)
    (modify-syntax-entry ?| "." st)
    (modify-syntax-entry ?! "." st)
    (modify-syntax-entry ?= "." st)
    (modify-syntax-entry ?* "." st)

    ;; Parentheses, brackets, braces
    (modify-syntax-entry ?\( "()" st)
    (modify-syntax-entry ?\) ")(" st)
    (modify-syntax-entry ?\[ "(]" st)
    (modify-syntax-entry ?\] ")[" st)
    (modify-syntax-entry ?\{ "(}" st)
    (modify-syntax-entry ?\} "){" st)

    ;; Strings
    (modify-syntax-entry ?\" "\"" st)
    (modify-syntax-entry ?\' "\"" st)
    (modify-syntax-entry ?\\ "\\" st)

    ;; Underscore is part of word
    (modify-syntax-entry ?_ "w" st)

    ;; Single-line comment: ;
    (modify-syntax-entry ?\; "<" st)
    (modify-syntax-entry ?\n ">" st)

    ;; Hash for shebang
    (modify-syntax-entry ?# "'" st)

    st)
  "Syntax table for `nytrix-mode'.")

;;; Font-lock keywords

(defconst nytrix-keywords
  '("fn" "if" "else" "while" "for" "in" "try" "catch"
    "defer" "goto" "lambda" "return" "break" "continue" "use"
    "define" "def" "const" "match" "otherwise")
  "Nytrix language keywords.")

(defconst nytrix-builtins
  '("print" "input" "len" "range" "map" "filter" "reduce"
    "zip" "enumerate" "type_of" "repr_of" "is_callable"
    "tuple" "list" "dict" "set"
    "load8" "load16" "load32" "load64"
    "store8" "store16" "store32" "store64"
    "malloc" "free" "set_idx" "get" "list_len" "list_clone" "sort"
    "rt_dlopen" "rt_dlsym" "rt_syscall")
  "Nytrix built-in functions.")

(defconst nytrix-constants
  '("true" "false" "nil")
  "Nytrix constants.")

(defconst nytrix-std-modules
  '("io" "fmt" "collections" "dict" "set" "queue" "heap"
    "str" "bytes" "char" "math" "logic" "iter" "itertools"
    "iterutils" "path" "fs" "os" "stat" "sys" "repr" "equal"
    "bar" "requests" "zcore" "reflect" "ffi" "mod")
  "Nytrix standard library modules.")

(defvar nytrix-font-lock-keywords
  `(;; Shebang on first line
    ("^#!.*$" . font-lock-comment-face)

    ;; Use statements with module paths
    ("\\<use\\s-+\\([A-Za-z_][A-Za-z0-9_.]*\\)"
     (1 font-lock-type-face))

    ;; Use statements with module paths - names
    ("\\<use\\s-+\\([A-Za-z_][A-Za-z0-9_]*\\(?:\\.[A-Za-z_][A-Za-z0-9_]*\\)*\\)"
     (1 font-lock-type-face))

    ;; Multi-line comments ;* ... *;
    (";\\*\\(?:.\\|\n\\)*?\\*;" . font-lock-comment-face)

    ;; Docstrings (handled by syntactic face function)
    (nytrix--match-docstring (0 font-lock-doc-face t))

    ;; Keywords
    (,(regexp-opt nytrix-keywords 'words) . font-lock-keyword-face)

    ;; Constants
    (,(regexp-opt nytrix-constants 'words) . font-lock-constant-face)

    ;; Built-in functions
    (,(regexp-opt nytrix-builtins 'words) . font-lock-builtin-face)

    ;; Standard library modules
    (,(concat "\\<\\(" (regexp-opt nytrix-std-modules) "\\)\\.")
     1 font-lock-type-face)

    ;; Function definitions
    ("\\<fn\\s-+\\([A-Za-z_][A-Za-z0-9_]*\\)" 1 font-lock-function-name-face)

    ;; Function calls
    ("\\<\\([A-Za-z_][A-Za-z0-9_]*\\)\\s-*(" 1 font-lock-function-name-face)

    ;; Method calls
    ("\\.\\([A-Za-z_][A-Za-z0-9_]*\\)\\s-*(" 1 font-lock-function-name-face)

    ;; Numbers
    ("\\<0[xX][0-9A-Fa-f]+\\>" . font-lock-constant-face)
    ("\\<0[oO][0-7]+\\>" . font-lock-constant-face)
    ("\\<0[bB][01]+\\>" . font-lock-constant-face)
    ("\\<[0-9]+\\.[0-9]*\\(?:[eE][+-]?[0-9]+\\)?\\>" . font-lock-constant-face)
    ("\\<\\.[0-9]+\\(?:[eE][+-]?[0-9]+\\)?\\>" . font-lock-constant-face)
    ("\\<[0-9]+[eE][+-]?[0-9]+\\>" . font-lock-constant-face)
    ("\\<[0-9]+\\>" . font-lock-constant-face)

    ;; Regular strings (non-docstrings)
    ("\"\\(?:[^\"\\]\\|\\\\.\\)*\"" . font-lock-string-face)
    ("'\\(?:[^'\\]\\|\\\\.\\)*'" . font-lock-string-face)

    ;; Labels (for goto)
    ("^\\s-*\\([A-Za-z_][A-Za-z0-9_]*\\):" 1 font-lock-constant-face))
  "Font lock keywords for Nytrix mode.")

(defun nytrix--match-docstring (limit)
  "Match docstrings for font-lock up to LIMIT.
A docstring is a string literal that appears as the first
non-whitespace/comment token after a function's opening brace."
  (catch 'found
    (while (re-search-forward "\\<fn\\>" limit t)
      (when (re-search-forward "{" limit t)
        (let ((brace-pos (match-beginning 0)))
          (save-excursion
            (goto-char (1+ brace-pos))
            (skip-chars-forward " \t\n")
            ;; Skip comments
            (while (looking-at ";.*$")
              (forward-line 1)
              (skip-chars-forward " \t\n"))
            ;; Check if we're at a string
            (when (looking-at "\"\\(?:[^\"\\]\\|\\\\.\\)*\"")
              (set-match-data (list (match-beginning 0) (match-end 0)))
              (goto-char (match-end 0))
              (throw 'found t))))))))

(defun nytrix--syntactic-face (ppss)
  "Return syntactic face for position with parse state PPSS."
  (cond
   ((nth 3 ppss)  ; In string
    (if (save-excursion
          (goto-char (nth 8 ppss))
          (nytrix--is-docstring-start-p))
        font-lock-doc-face
      font-lock-string-face))
   ((nth 4 ppss) font-lock-comment-face)
   (t nil)))

(defun nytrix--is-docstring-start-p ()
  "Return non-nil if point is at the start of a docstring."
  (save-excursion
    (skip-chars-backward " \t\n")
    ;; Skip comments
    (while (and (not (bobp))
                (save-excursion
                  (beginning-of-line)
                  (looking-at "^[ \t]*;")))
      (forward-line -1)
      (end-of-line)
      (skip-chars-backward " \t"))
    (and (eq (char-before) ?{)
         (save-excursion
           (backward-char)
           (skip-chars-backward " \t\n")
           (skip-chars-backward "^[:space:]")
           (looking-back "\\<fn\\s-+\\(?:\\sw\\|\\s_\\)+"
                         (line-beginning-position -3))))))

;;; Indentation

(defun nytrix-indent-line ()
  "Indent current line as Nytrix code."
  (interactive)
  (let* ((indent (nytrix-calculate-indentation)))
    (when indent
      (save-excursion
        (beginning-of-line)
        (skip-chars-forward " \t")
        (let ((shift (- indent (current-column))))
          (when (not (zerop shift))
            (indent-line-to indent))))
      (when (< (current-column) indent)
        (move-to-column indent)))))

(defun nytrix-calculate-indentation ()
  "Calculate the indentation for the current line."
  (save-excursion
    (beginning-of-line)
    (let ((ppss (syntax-ppss)))
      (cond
       ;; Inside a string (docstring)
       ((nth 3 ppss)
        (if (nytrix--in-docstring-p)
            (current-indentation)  ; Keep docstring indentation
          (current-indentation)))

       ;; Line starts with closing brace
       ((looking-at "^[ \t]*}")
        (nytrix--closing-brace-indent))

       ;; First line in buffer
       ((bobp) 0)

       ;; Default: calculate based on previous line
       (t (nytrix--default-indent))))))

(defun nytrix--in-docstring-p ()
  "Return non-nil if point is in a docstring."
  (save-excursion
    (let ((ppss (syntax-ppss)))
      (when (nth 3 ppss)  ; In a string
        (goto-char (nth 8 ppss))  ; Go to string start
        (nytrix--is-docstring-start-p)))))

(defun nytrix--closing-brace-indent ()
  "Calculate indentation for a line starting with closing brace."
  (save-excursion
    (beginning-of-line)
    (forward-char)
    (condition-case nil
        (progn
          (backward-up-list)
          (current-indentation))
      (error 0))))

(defun nytrix--default-indent ()
  "Calculate default indentation based on previous lines."
  (save-excursion
    (forward-line -1)
    ;; Skip empty lines and comments
    (while (and (not (bobp))
                (looking-at "^[ \t]*$\\|^[ \t]*;"))
      (forward-line -1))
    (let ((prev-indent (current-indentation)))
      (end-of-line)
      (skip-chars-backward " \t")
      (cond
       ;; Previous line ends with opening brace
       ((eq (char-before) ?{)
        (+ prev-indent nytrix-indent-offset))

       ;; Otherwise keep same indentation
       (t prev-indent)))))

;;; Header statistics update

(defun nytrix-count-functions ()
  "Count the number of function definitions in the current buffer."
  (save-excursion
    (goto-char (point-min))
    (let ((count 0))
      (while (re-search-forward "^\\s-*fn\\s-+[A-Za-z_][A-Za-z0-9_]*" nil t)
        (setq count (1+ count)))
      count)))

(defun nytrix-count-variables ()
  "Count the number of top-level variable definitions in the current buffer.
Only counts define/def/const that appear outside of function bodies."
  (save-excursion
    (goto-char (point-min))
    (let ((count 0))
      (while (re-search-forward "^\\s-*\\(const\\|def\\|define\\)\\s-+[A-Za-z_][A-Za-z0-9_]*" nil t)
        ;; Check if we're inside a function by looking for a function definition before this line
        (save-excursion
          (let ((var-pos (point))
                (in-function nil))
            ;; Go back and find the nearest function start
            (goto-char (line-beginning-position))
            (when (re-search-backward "^\\s-*fn\\s-+[A-Za-z_][A-Za-z0-9_]*\\s-*([^)]*)\\s-*{" nil t)
              (let ((fn-start (point)))
                ;; Now find the matching closing brace
                (goto-char (match-end 0))
                (condition-case nil
                    (progn
                      (backward-char)
                      (forward-sexp)
                      ;; If var-pos is between fn start and fn end, it's inside the function
                      (when (< var-pos (point))
                        (setq in-function t)))
                  (error nil))))
            ;; Only count if not inside a function
            (unless in-function
              (setq count (1+ count))))))
      count)))

(defun nytrix-update-header-stats ()
  "Update Function and Variable counts in the file header."
  (interactive)
  (save-excursion
    (goto-char (point-min))
    (let ((fn-count (nytrix-count-functions))
          (var-count (nytrix-count-variables))
          (modified nil))
      ;; Update Function count
      (goto-char (point-min))
      (when (re-search-forward "^;; Function:\\s-*\\([0-9]+\\)" nil t)
        (let ((current-count (string-to-number (match-string 1))))
          (unless (= current-count fn-count)
            (replace-match (format ";; Function:  %d" fn-count))
            (setq modified t))))
      ;; Update Variables count
      (goto-char (point-min))
      (when (re-search-forward "^;; Variables:\\s-*\\([0-9]+\\)" nil t)
        (let ((current-count (string-to-number (match-string 1))))
          (unless (= current-count var-count)
            (replace-match (format ";; Variables: %d" var-count))
            (setq modified t))))
      ;; Save silently if we made changes
      (when modified
        (let ((inhibit-message t))
          (basic-save-buffer))))))

(defun nytrix-after-save-hook ()
  "Hook to update header statistics after saving."
  (when (eq major-mode 'nytrix-mode)
    (nytrix-update-header-stats)))

;;; Imenu support with caching

(defvar-local nytrix--docstring-cache nil
  "Cache for function docstrings. Hash table mapping function names to docstrings.")

(defun nytrix--cache-docstrings ()
  "Build a cache of all function docstrings in the current buffer."
  (let ((cache (make-hash-table :test 'equal)))
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward "^\\s-*fn\\s-+\\([A-Za-z_][A-Za-z0-9_]*\\)" nil t)
        (let* ((name (match-string-no-properties 1))
               (pos (match-beginning 1))
               (docstring (nytrix--get-function-docstring pos)))
          (when docstring
            (puthash name docstring cache)))))
    cache))

(defun nytrix--invalidate-docstring-cache ()
  "Invalidate the docstring cache."
  (setq nytrix--docstring-cache nil))

(defun nytrix--get-cached-docstring (name)
  "Get cached docstring for function NAME, rebuilding cache if needed."
  (unless nytrix--docstring-cache
    (setq nytrix--docstring-cache (nytrix--cache-docstrings)))
  (gethash name nytrix--docstring-cache))

(defun nytrix--get-function-docstring (pos)
  "Get the first line of the docstring for function at POS."
  (save-excursion
    (goto-char pos)
    ;; Find the opening brace
    (when (re-search-forward "{" nil t)
      (skip-chars-forward " \t\n")
      ;; Skip comments
      (while (looking-at ";.*$")
        (forward-line 1)
        (skip-chars-forward " \t\n"))
      ;; Check if we're at a docstring
      (when (looking-at "\"\\([^\"\\]\\|\\\\\"\\)*\"")
        (let* ((docstring-start (1+ (point)))
               (docstring-end (1- (match-end 0)))
               (docstring (buffer-substring-no-properties docstring-start docstring-end)))
          ;; Return just the first line if multiline, truncate if too long
          (let ((first-line (car (split-string docstring "\n" t))))
            (if (> (length first-line) 80)
                (concat (substring first-line 0 77) "...")
              first-line)))))))

(defun nytrix-imenu-create-index ()
  "Create an imenu index for Nytrix functions."
  (let ((index '())
        (case-fold-search nil))
    ;; Ensure cache is built
    (unless nytrix--docstring-cache
      (setq nytrix--docstring-cache (nytrix--cache-docstrings)))
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward "^\\s-*fn\\s-+\\([A-Za-z_][A-Za-z0-9_]*\\)" nil t)
        (let* ((name (match-string-no-properties 1))
               (pos (match-beginning 1)))
          (push (cons name pos) index))))
    (nreverse index)))

;;; Completion annotation for imenu

(defun nytrix-imenu-annotate (cand)
  "Annotate imenu candidate CAND with its docstring."
  (when-let ((docstring (nytrix--get-cached-docstring cand)))
    (concat
     (propertize " " 'display '(space :align-to center))
     (propertize docstring 'face 'font-lock-doc-face))))


;;; Xref support

(defun nytrix-xref-backend ()
  "Return the xref backend for `nytrix-mode'."
  'nytrix)

(cl-defmethod xref-backend-identifier-at-point ((_backend (eql nytrix)))
  "Return the identifier at point."
  (let ((bounds (bounds-of-thing-at-point 'symbol)))
    (when bounds
      (buffer-substring-no-properties (car bounds) (cdr bounds)))))

(defun nytrix--find-enclosing-function ()
  "Find the enclosing function definition, returning (start . end) positions or nil."
  (save-excursion
    (let ((orig-pos (point)))
      ;; Search backward for function definition
      (when (re-search-backward "^\\s-*fn\\s-+\\([A-Za-z_][A-Za-z0-9_]*\\)" nil t)
        (let ((fn-start (point)))
          ;; Find the opening brace
          (when (re-search-forward "{" nil t)
            (backward-char)
            (let ((brace-start (point)))
              (condition-case nil
                  (progn
                    (forward-sexp)
                    (let ((fn-end (point)))
                      ;; Check if original position is within function bounds
                      (when (and (>= orig-pos brace-start)
                                 (<= orig-pos fn-end))
                        (cons fn-start fn-end))))
                (error nil)))))))))

(cl-defmethod xref-backend-definitions ((_backend (eql nytrix)) identifier)
  "Find definitions of IDENTIFIER.
Searches for:
1. Function parameters within the enclosing function (case-insensitive if uppercase)
2. Local variables (def) within the enclosing function
3. Global definitions (define)
4. Function definitions (fn)"
  (let ((locations nil)
        (case-fold-search nil)
        (enclosing-fn (nytrix--find-enclosing-function))
        ;; Check if identifier is all uppercase (for docstring references)
        (lowercase-id (if (string= identifier (upcase identifier))
                          (downcase identifier)
                        identifier)))

    (save-excursion
      ;; If we're inside a function, check for parameter definition first
      (when enclosing-fn
        (goto-char (car enclosing-fn))
        ;; Find the function's parameter list
        (when (re-search-forward "^\\s-*fn\\s-+[A-Za-z_][A-Za-z0-9_]*\\s-*(\\([^)]*\\))" (cdr enclosing-fn) t)
          (let ((params-start (match-beginning 1))
                (params-end (match-end 1)))
            ;; Search for the identifier in the parameter list (exact match)
            (goto-char params-start)
            (while (re-search-forward
                    (concat "\\<" (regexp-quote identifier) "\\>")
                    params-end t)
              (push (xref-make (format "parameter %s" identifier)
                              (xref-make-buffer-location
                               (current-buffer)
                               (match-beginning 0)))
                    locations))
            ;; If no exact match and identifier is uppercase, try lowercase
            (when (and (null locations)
                       (not (string= identifier lowercase-id)))
              (goto-char params-start)
              (while (re-search-forward
                      (concat "\\<" (regexp-quote lowercase-id) "\\>")
                      params-end t)
                (push (xref-make (format "parameter %s" lowercase-id)
                                (xref-make-buffer-location
                                 (current-buffer)
                                 (match-beginning 0)))
                      locations))))))

      ;; If we're inside a function, search for local 'def'
      (when enclosing-fn
        (goto-char (car enclosing-fn))
        (while (re-search-forward
                (concat "\\<def\\s-+" (regexp-quote identifier) "\\s-*=")
                (cdr enclosing-fn) t)
          (push (xref-make (format "def %s" identifier)
                          (xref-make-buffer-location
                           (current-buffer)
                           (match-beginning 0)))
                locations)))

      ;; Search for global 'define' definitions
      (goto-char (point-min))
      (while (re-search-forward
              (concat "^\\s-*define\\s-+" (regexp-quote identifier) "\\s-*=")
              nil t)
        (push (xref-make (format "define %s" identifier)
                        (xref-make-buffer-location
                         (current-buffer)
                         (match-beginning 0)))
              locations))

      ;; Search for function definitions
      (goto-char (point-min))
      (while (re-search-forward
              (concat "^\\s-*fn\\s-+" (regexp-quote identifier) "\\s-*(")
              nil t)
        (push (xref-make (format "fn %s" identifier)
                        (xref-make-buffer-location
                         (current-buffer)
                         (match-beginning 0)))
              locations)))

    (nreverse locations)))

(cl-defmethod xref-backend-identifier-completion-table ((_backend (eql nytrix)))
  "Return a completion table for identifiers."
  (let ((identifiers nil))
    (save-excursion
      ;; Collect function names
      (goto-char (point-min))
      (while (re-search-forward "^\\s-*fn\\s-+\\([A-Za-z_][A-Za-z0-9_]*\\)" nil t)
        (push (match-string-no-properties 1) identifiers))

      ;; Collect global definitions
      (goto-char (point-min))
      (while (re-search-forward "^\\s-*define\\s-+\\([A-Za-z_][A-Za-z0-9_]*\\)" nil t)
        (push (match-string-no-properties 1) identifiers))

      ;; Collect local definitions if inside a function
      (let ((enclosing-fn (nytrix--find-enclosing-function)))
        (when enclosing-fn
          (goto-char (car enclosing-fn))
          (while (re-search-forward "\\<def\\s-+\\([A-Za-z_][A-Za-z0-9_]*\\)" (cdr enclosing-fn) t)
            (push (match-string-no-properties 1) identifiers)))))

    (delete-dups identifiers)))

;;; Navigation

(defun nytrix-beginning-of-defun (&optional arg)
  "Move backward to the beginning of a defun.
With ARG, do it that many times."
  (interactive "^p")
  (unless arg (setq arg 1))
  (let ((case-fold-search nil))
    (if (< arg 0)
        (nytrix-end-of-defun (- arg))
      (dotimes (_ arg)
        (when (re-search-backward "^\\s-*fn\\s-+" nil t)
          (beginning-of-line))))))

(defun nytrix-end-of-defun (&optional arg)
  "Move forward to the end of a defun.
With ARG, do it that many times."
  (interactive "^p")
  (unless arg (setq arg 1))
  (let ((case-fold-search nil))
    (if (< arg 0)
        (nytrix-beginning-of-defun (- arg))
      (dotimes (_ arg)
        (when (re-search-forward "^\\s-*fn\\s-+" nil t)
          (when (re-search-forward "{" nil t)
            (backward-char)
            (forward-sexp)
            (forward-line)))))))

;;; Mode definition

;;;###autoload
(define-derived-mode nytrix-mode prog-mode "Nytrix"
  "Major mode for editing Nytrix code.

\\{nytrix-mode-map}"
  :syntax-table nytrix-mode-syntax-table
  :group 'nytrix

  ;; Font lock
  (setq-local font-lock-defaults
              '(nytrix-font-lock-keywords
                nil nil nil nil
                (font-lock-syntactic-face-function . nytrix--syntactic-face)))
  (setq-local font-lock-multiline t)

  ;; Comments
  (setq-local comment-start "; ")
  (setq-local comment-end "")
  (setq-local comment-start-skip ";+\\s-*")
  (setq-local comment-use-syntax t)

  ;; Indentation
  (setq-local indent-line-function #'nytrix-indent-line)
  (setq-local tab-width nytrix-indent-offset)
  (setq-local indent-tabs-mode nil)
  (setq-local electric-indent-chars
              (append '(?{ ?} ?\n) electric-indent-chars))

  ;; Electric pairs
  (setq-local electric-pair-pairs '((?{ . ?}) (?\[ . ?\]) (?\( . ?\))))
  (setq-local electric-pair-text-pairs electric-pair-pairs)

  ;; Imenu
  (setq-local imenu-create-index-function #'nytrix-imenu-create-index)
  (setq-local imenu-case-fold-search nil)

  ;; Set up completion annotations for imenu
  (setq-local completion-extra-properties
              (list :annotation-function #'nytrix-imenu-annotate))

  ;; Register with Marginalia if available
  (with-eval-after-load 'marginalia
    (add-to-list 'marginalia-annotators
                 '(imenu nytrix-imenu-annotate builtin none)))

  ;; Xref
  (add-hook 'xref-backend-functions #'nytrix-xref-backend nil t)

  ;; Beginning/end of defun
  (setq-local beginning-of-defun-function #'nytrix-beginning-of-defun)
  (setq-local end-of-defun-function #'nytrix-end-of-defun)

  ;; Add after-save hook for header stats
  (add-hook 'after-save-hook #'nytrix-after-save-hook nil t)

  ;; Invalidate cache on buffer changes
  (add-hook 'after-change-functions
            (lambda (&rest _) (nytrix--invalidate-docstring-cache))
            nil t))

;;; File association

;;;###autoload
(add-to-list 'auto-mode-alist '("\\.ny\\'" . nytrix-mode))

(provide 'nytrix-mode)

;;; nytrix-mode.el ends here
