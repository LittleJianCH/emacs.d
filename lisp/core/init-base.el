;;; init-base.el --- Basic behavior -*- lexical-binding: t; -*-

(setq inhibit-startup-screen t
      initial-scratch-message nil
      use-short-answers t
      ring-bell-function #'ignore
      make-backup-files t
      backup-by-copying t
      version-control t
      kept-new-versions 5
      kept-old-versions 2
      delete-old-versions t
      create-lockfiles nil
      scroll-conservatively 101
      ;; No margin: with pixel-precise touchpad scrolling, a margin makes
      ;; redisplay pull the window back to a line start to keep point
      ;; clear of the edge, so the window jumps up while scrolling down.
      scroll-margin 0
      read-process-output-max (* 1024 1024)
      sentence-end-double-space nil
      require-final-newline t)

(defun my/scroll-down-with-point (&optional n)
  "Scroll the text up N screen lines, moving point with it.
Point keeps its place on the screen.  At the end of the buffer, where the
text can't scroll, only point moves."
  (interactive "p")
  (my/scroll-with-point (or n 1)))

(defun my/scroll-up-with-point (&optional n)
  "Scroll the text down N screen lines, moving point with it.
Point keeps its place on the screen.  At the start of the buffer, where the
text can't scroll, only point moves."
  (interactive "p")
  (my/scroll-with-point (- (or n 1))))

(defun my/scroll-with-point (n)
  "Scroll N screen lines, down if N is positive, keeping point on the screen."
  (let ((scroll-preserve-screen-position 'always))
    (condition-case nil
        (if (> n 0) (scroll-up-line n) (scroll-down-line (- n)))
      ((beginning-of-buffer end-of-buffer)
       (ignore-errors (line-move n))))))

(setq-default indent-tabs-mode nil
              tab-width 4
              fill-column 88)
(prefer-coding-system 'utf-8-unix)

;;; Keep state files together under var/, out of git

(defconst my/var-dir (expand-file-name "var/" user-emacs-directory))
(dolist (dir '("" "backups/" "auto-save/"))
  (make-directory (expand-file-name dir my/var-dir) t))

(defun my/var (name)
  "Return the full path of NAME under var/."
  (expand-file-name name my/var-dir))

(setq backup-directory-alist `(("." . ,(my/var "backups/")))
      auto-save-file-name-transforms `((".*" ,(my/var "auto-save/") t))
      auto-save-list-file-prefix (my/var "auto-save/.saves-")
      recentf-save-file (my/var "recentf")
      savehist-file (my/var "history")
      save-place-file (my/var "places")
      bookmark-default-file (my/var "bookmarks")
      project-list-file (my/var "projects")
      transient-history-file (my/var "transient/history.el")
      transient-levels-file (my/var "transient/levels.el")
      transient-values-file (my/var "transient/values.el")
      url-configuration-directory (my/var "url/")
      tramp-persistency-file-name (my/var "tramp")
      org-id-locations-file (my/var "org-id-locations")
      custom-file (expand-file-name "custom.el" user-emacs-directory))
(defcustom my/site-directory (expand-file-name "site" user-emacs-directory)
  "Directory of the optional private site repository, or nil to disable it.
Set this in custom.el before the site layer is initialized."
  :type '(choice (const :tag "禁用" nil) directory)
  :group 'convenience)

(load custom-file 'noerror 'nomessage)

(defun my/site-initialize ()
  "Add the private Lisp directory and load its optional site-init.el.
Report site initialization errors without interrupting startup.  Batch
runs (tests, compile checks) skip the default directory, so they see only
the public configuration unless `my/site-directory' was set explicitly."
  (when (and my/site-directory (file-directory-p my/site-directory)
             (not (and noninteractive
                       (equal my/site-directory
                              (eval (car (get 'my/site-directory
                                              'standard-value))
                                    t)))))
    (add-to-list 'load-path (expand-file-name "lisp" my/site-directory))
    (let ((file (expand-file-name "site-init.el" my/site-directory)))
      (when (file-exists-p file)
        (condition-case err
            (load file nil t t)
          (error (display-warning 'init-site
                                  (format "私有配置加载失败：%s"
                                          (error-message-string err))
                                  :warning)))))))

;;; Common built-in modes

(delete-selection-mode 1)
(show-paren-mode 1)
(electric-pair-mode 1)
(column-number-mode 1)
(savehist-mode 1)
(save-place-mode 1)
(require 'recentf)
(setq recentf-max-saved-items 200)
(add-to-list 'recentf-exclude #'file-remote-p)
(dolist (directory (list my/var-dir package-user-dir))
  (dolist (path (list directory (file-truename directory)))
    (add-to-list 'recentf-exclude
                 (concat "\\`" (regexp-quote (file-name-as-directory path))) t)))
(recentf-mode 1)
(repeat-mode 1)

;; Agents modify files externally, so buffers must refresh promptly;
;; non-file buffers (dired etc.) are refreshed too.  A reverted buffer still
;; refreshes its VC state; `auto-revert-check-vc-info' would also run git every
;; second in each buffer left to polling, while watched buffers never got it.
(setq auto-revert-interval 1
      auto-revert-avoid-polling t
      auto-revert-check-vc-info nil
      global-auto-revert-non-file-buffers t
      auto-revert-verbose nil)
(global-auto-revert-mode 1)

(add-hook 'prog-mode-hook #'display-line-numbers-mode)
(add-hook 'prog-mode-hook #'hl-line-mode)
(add-hook 'text-mode-hook #'visual-line-mode)

(defun my/truncate-lines ()
  "Show long lines truncated instead of wrapped in this buffer.
Config modes such as `toml-ts-mode' derive from `text-mode', so undo the
`visual-line-mode' it turned on."
  (visual-line-mode -1)
  (setq-local truncate-lines t))

;; Code is not wrapped; scroll horizontally to read long lines.
(dolist (hook '(prog-mode-hook conf-mode-hook toml-ts-mode-hook yaml-ts-mode-hook))
  (add-hook hook #'my/truncate-lines))

;;; macOS

;; When the GUI is launched from the Dock, inherit PATH from a login shell
;; so claude / codex / rg can be found.
(use-package exec-path-from-shell
  :ensure t
  :if (or (daemonp) (memq window-system '(mac ns x)))
  :custom
  (exec-path-from-shell-arguments '("-l"))
  (exec-path-from-shell-variables '("PATH" "MANPATH"))
  :config
  (exec-path-from-shell-initialize))


;; Nix's installer may configure only interactive shells.  Keep GUI Emacs
;; usable even when its login shell omits the profile directories.
(defun my/nix-profile-paths ()
  "Add existing Nix profile bin directories to PATH and exec-path."
  (dolist (directory (reverse
                      (list (expand-file-name "~/.nix-profile/bin")
                            "/nix/var/nix/profiles/default/bin")))
    (when (file-directory-p directory)
      (add-to-list 'exec-path directory)
      (let ((paths (split-string (or (getenv "PATH") "") path-separator t)))
        (unless (member directory paths)
          (setenv "PATH" (mapconcat #'identity (cons directory paths)
                                   path-separator)))))))

(my/nix-profile-paths)

(require 'init-input)

;;; Vim keybinding toggle

(defcustom my/use-evil t
  "Non-nil means load evil (Vim keys, see init-evil.el) at startup.
nil means use the native Emacs keybindings.  Toggle it in a running
session with `my/toggle-evil'."
  :type 'boolean
  :group 'convenience)

;; evil-collection needs these set before evil loads, which can happen without
;; init-evil too (a plain M-x evil-mode autoloads evil), so set them up front.
(setq-default evil-want-integration t
              evil-want-keybinding nil)

(defun my/toggle-evil (&optional save)
  "Turn evil on or off in the current Emacs.
With SAVE (prefix argument), also save the new state as the default
for future sessions."
  (interactive "P")
  (let ((on (not (bound-and-true-p evil-mode))))
    (if on
        (if (featurep 'init-evil) (evil-mode 1) (require 'init-evil))
      (evil-mode -1))
    (setq my/use-evil on)
    (when save (customize-save-variable 'my/use-evil on))
    (message "evil 已%s%s" (if on "开启" "关闭") (if save "，并保存为默认" ""))))

;;; Convenience commands

(defun my/open-init-file ()
  "Open init.el in the config directory."
  (interactive)
  (find-file (expand-file-name "init.el" user-emacs-directory)))
(keymap-global-set "C-c i" #'my/open-init-file)

(provide 'init-base)
;;; init-base.el ends here
