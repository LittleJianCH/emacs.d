;;; lang-go.el --- Go development environment -*- lexical-binding: t; -*-

;;; Commentary:

;; go-ts-mode (built in) + eglot/gopls + go commands.  Saving a buffer
;; organizes imports and formats it through gopls.
;;
;; Keys in go-ts-mode:
;;   C-c C-c    pick and run a go subcommand (build / vet / test / run ...)
;;   C-c C-r    go run .
;;   C-c C-k    rerun the last go command
;;   C-c C-t t  run the test at point (built in; C-c C-t f file, C-c C-t p package)
;;   C-c C-d    insert a doc comment for the declaration at point (built in)
;; Evil has them under SPC l: c go, x run, k rerun, t test at point,
;; T test file, p test package, d doc comment.

;;; Code:

(require 'treesit)
(require 'init-env)

(declare-function eglot-ensure "eglot")
(defvar savehist-additional-variables)

(declare-function eglot-code-actions "eglot")
(declare-function eglot-current-server "eglot")
(declare-function eglot-execute "eglot")
(declare-function eglot-managed-p "eglot")
(declare-function evil-define-key* "evil-core")
(declare-function my/go-evil-keys "lang-go")
(defvar go-ts-indent-offset)
(defvar go-ts-mode-map)

(defcustom my/gopls-command '("gopls")
  "Command used to start gopls."
  :type '(repeat string)
  :group 'tools)

(defcustom my/gopls-options
  '(:hints (:parameterNames t
            :rangeVariableTypes t
            :constantValues t))
  "The initializationOptions passed to gopls.
Per-project settings belong in `eglot-workspace-configuration'."
  :type 'sexp
  :group 'tools)

;;; go commands

(defvar my/go-history '("build ./..." "vet ./..." "test ./..." "run ." "mod tidy")
  "History of go subcommands.")

(with-eval-after-load 'savehist
  (add-to-list 'savehist-additional-variables 'my/go-history))

(defun my/go-module-root ()
  "Return the directory of the nearest go.mod, else `default-directory'."
  (or (locate-dominating-file default-directory "go.mod")
      default-directory))

(defun my/go (command)
  "Run go COMMAND in the module root."
  (interactive
   (list (completing-read "go " my/go-history nil nil nil
                          'my/go-history (car my/go-history))))
  (let ((default-directory (my/go-module-root)))
    (compile (concat "go " command))))

(defun my/go-run ()
  "Run the package in the current directory."
  (interactive)
  (compile "go run ."))

;;; Mode

(defun my/go-organize-imports ()
  "Apply gopls's organize-imports action, if it offers one."
  (when-let* (((and (fboundp 'eglot-managed-p) (eglot-managed-p)))
              (action (car (eglot-code-actions (point-min) (point-max)
                                               "source.organizeImports"))))
    (eglot-execute (eglot-current-server) action)))

(defun my/go-setup ()
  "Set up a Go buffer: indentation and import organizing on save."
  ;; gofmt indents with one tab per level; go-ts-mode's 8-column offset
  ;; would insert two tabs per level with a 4-column `tab-width'.
  (setq-local go-ts-indent-offset tab-width)
  ;; Depth -10: organize imports before `my/eglot-format-on-save' formats.
  (add-hook 'before-save-hook #'my/go-organize-imports -10 t))

(use-package go-ts-mode
  :mode (("\\.go\\'" . go-ts-mode)
         ("/go\\.mod\\'" . go-mod-ts-mode)
         ("/go\\.work\\'" . go-work-ts-mode))
  :hook ((go-ts-mode . my/eglot-format-on-save)
         (go-ts-mode . my/go-setup))
  :bind (:map go-ts-mode-map
         ("C-c C-c" . my/go)
         ("C-c C-r" . my/go-run)
         ("C-c C-k" . recompile)))

(defvar-keymap my/go-command-map
  :doc "Go commands under the language leader, next to Eglot's."
  "c" #'my/go
  "x" #'my/go-run
  "k" #'recompile
  "t" 'go-ts-mode-test-function-at-point
  "T" 'go-ts-mode-test-this-file
  "p" 'go-ts-mode-test-this-package
  "d" 'go-ts-mode-docstring)

(with-eval-after-load 'evil
  (defun my/go-evil-keys ()
    "Install Go's language leader in Evil command states."
    (evil-define-key* '(normal motion visual) go-ts-mode-map
      (kbd "<leader>l") my/go-command-map))
  (with-eval-after-load 'go-ts-mode
    (my/go-evil-keys)))

(defun my/go-environment-ready ()
  "Start Eglot in Go buffers once their project environment is ready."
  (when (and (derived-mode-p 'go-ts-mode 'go-mod-ts-mode 'go-work-ts-mode)
             (my/environment-ready-p))
    (require 'eglot)
    (unless (eglot-managed-p)
      (eglot-ensure))))

(add-hook 'my/environment-ready-hook #'my/go-environment-ready)
(add-hook 'after-change-major-mode-hook #'my/go-environment-ready 90)

(defun my/gopls-contact (&rest _)
  "Return the latest gopls command and options.
Called by Eglot each time it connects to gopls."
  (unless (my/environment-ready-p)
    (user-error "Go 项目环境尚未就绪，请等待加载完成或允许项目环境"))
  `(,@my/gopls-command :initializationOptions ,my/gopls-options))

(defvar eglot-server-programs)
(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               '((go-ts-mode go-mod-ts-mode go-work-ts-mode go-mode)
                 . my/gopls-contact)))

(provide 'lang-go)
;;; lang-go.el ends here
