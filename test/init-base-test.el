;;; init-base-test.el --- Tests for init-base -*- lexical-binding: t; -*-

;;; Commentary:

;; Run with the other tests (see AGENTS.md), or alone:
;;   emacs --batch --init-directory=. -l init.el -l test/init-base-test.el \
;;         -f ert-run-tests-batch-and-exit

;;; Code:

(require 'test-helper
         (expand-file-name "test-helper.el"
                           (file-name-directory (or load-file-name buffer-file-name))))
(require 'ert)

(defvar treesit-auto-install-grammar)
(defvar magit-blame-mode)
(defvar evil-mode)

(ert-deftest init-base-recentf-excludes-runtime-package-and-remote-files ()
  "Recent files omit both spellings of state paths and all remote paths."
  (dolist (directory (list my/var-dir package-user-dir))
    (dolist (path (list directory (file-truename directory)))
      (should-not (recentf-include-p (expand-file-name "example.el" path)))))
  (should-not (recentf-include-p "/rpc:dev:/tmp/foo"))
  (should (recentf-include-p (expand-file-name "init.el" user-emacs-directory))))

(ert-deftest init-completion-file-category-includes-orderless ()
  "File completion can fall back to Orderless after partial completion."
  (should (equal (alist-get 'file completion-category-overrides)
                 '((styles partial-completion orderless)))))

(ert-deftest init-base-site-before-agent-loop ()
  "custom.el selects a private layer that extends the normal agent loop."
  (let* ((directory (make-temp-file "init-site-" t))
         (site (expand-file-name "private" directory))
         (lisp (expand-file-name "lisp" site))
         (default-directory directory))
    (unwind-protect
        (progn
          (make-directory lisp t)
          (make-symbolic-link (expand-file-name "lisp" emx-test--checkout)
                              (expand-file-name "lisp" directory))
          (with-temp-file (expand-file-name "custom.el" directory)
            (prin1 `(setq my/site-directory ,site my/agents nil
                          my/languages nil my/apps nil my/use-evil nil)
                   (current-buffer)))
          (with-temp-file (expand-file-name "site-init.el" site)
            (insert "(add-to-list 'my/agents 'acme)\n"))
          (with-temp-file (expand-file-name "agent-acme.el" lisp)
            (insert "(agent-session-define-agent acme :title \"Acme\" :backend emx\n"
                    "  :executable \"acme\" :emx-agent \"acme\")\n"
                    "(provide 'agent-acme)\n"))
          (with-temp-buffer
            (let ((status
                   (call-process
                    (expand-file-name invocation-name invocation-directory)
                    nil t nil "--batch" "-Q" (concat "--init-directory=" directory)
                    "--eval" (prin1-to-string `(setq package-user-dir ,package-user-dir))
                    "-l" (expand-file-name "init.el" emx-test--checkout)
                    "--eval"
                    (prin1-to-string
                     `(progn
                        (cl-assert (equal my/site-directory ,site))
                        (cl-assert (equal my/agents '(acme)))
                        (cl-assert (featurep 'agent-acme))
                        (cl-assert (eq (agent-session--get 'acme :backend) 'emx)))))))
              (ert-info ((buffer-string)) (should (eql status 0))))))
      (delete-directory directory t))))

(ert-deftest init-base-site-optional ()
  "Disabled, absent and empty site directories leave startup usable."
  (let* ((directory (make-temp-file "init-site-" t))
         (load-path (copy-sequence load-path)))
    (unwind-protect
        (progn
          (dolist (site (list nil (expand-file-name "missing" directory)))
            (let ((my/site-directory site)
                  (before (copy-sequence load-path)))
              (my/site-initialize)
              (should (equal load-path before))))
          (let ((my/site-directory directory))
            (my/site-initialize)
            (should (member (expand-file-name "lisp" directory) load-path))))
      (delete-directory directory t))))

(ert-deftest init-base-site-default-skipped-in-batch ()
  "Batch runs ignore the default site directory, so tests stay public-only."
  (let* ((user-emacs-directory (file-name-as-directory
                                (make-temp-file "init-site-" t)))
         (my/site-directory (expand-file-name "site" user-emacs-directory))
         (load-path (copy-sequence load-path))
         (before (copy-sequence load-path)))
    (unwind-protect
        (progn
          (make-directory my/site-directory)
          (with-temp-file (expand-file-name "site-init.el" my/site-directory)
            (insert "(error \"default site loaded in batch\")\n"))
          (should noninteractive)
          (my/site-initialize)
          (should (equal load-path before)))
      (delete-directory user-emacs-directory t))))

(ert-deftest init-base-site-error-warns ()
  "An error in site-init.el warns without aborting startup."
  (let* ((my/site-directory (make-temp-file "init-site-" t))
         (load-path (copy-sequence load-path))
         warning)
    (unwind-protect
        (progn
          (with-temp-file (expand-file-name "site-init.el" my/site-directory)
            (insert "(error \"acme init failure\")\n"))
          (cl-letf (((symbol-function 'display-warning)
                     (lambda (&rest args) (setq warning args))))
            (my/site-initialize))
          (should (eq (car warning) 'init-site))
          (should (string-match-p "acme init failure" (cadr warning)))
          (should (eq (nth 2 warning) :warning)))
      (delete-directory my/site-directory t))))

(ert-deftest init-base-evil-keybinding-preset ()
  "evil's integration settings are set before evil can load by any path.
evil-collection warns when evil loaded with `evil-want-keybinding' on,
e.g. after a plain M-x evil-mode autoloaded it without init-evil."
  (should (default-value 'evil-want-integration))
  (should-not (default-value 'evil-want-keybinding)))

(ert-deftest init-base-scroll-with-point ()
  "C-j / C-k scroll a line and move point with it, keeping its screen row.
Scrolling needs a real display: run it in the running Emacs."
  (skip-unless (not noninteractive))
  (save-window-excursion
    (with-temp-buffer
      (dotimes (i 100) (insert (format "line %d\n" i)))
      (switch-to-buffer (current-buffer))
      (let ((row (lambda () (count-screen-lines (window-start) (point))))
            (line (lambda () (line-number-at-pos))))
        (goto-char (point-min))
        (forward-line 20)
        (move-to-column 3)
        (set-window-start nil (save-excursion (forward-line -5) (point)))
        (let ((row0 (funcall row)))
          (my/scroll-down-with-point)
          (should (= (funcall line) 22))
          (should (= (funcall row) row0))
          (should (= (current-column) 3))
          (my/scroll-up-with-point 2)
          (should (= (funcall line) 20))
          (should (= (funcall row) row0)))
        ;; At the start the text can't scroll: only point moves.
        (goto-char (point-min))
        (forward-line 3)
        (set-window-start nil (point-min))
        (my/scroll-up-with-point)
        (should (= (funcall line) 3))
        (should (= (window-start) (point-min)))))))

(ert-deftest init-base-no-scroll-margin ()
  "No scroll margin, which makes touchpad scrolling jump back."
  (should (= (default-value 'scroll-margin) 0)))

(ert-deftest init-base-third-party-warnings-not-logged ()
  "early-init.el keeps package noise out of *Warnings*, but not the rest.
Loaded in a subprocess: it also changes GC and frame settings."
  (let ((early (expand-file-name "early-init.el" user-emacs-directory)))
    (with-temp-buffer
      (should (zerop (call-process
                      (expand-file-name invocation-name invocation-directory)
                      nil '(t nil) nil "--batch" "-Q" "-l" early "--eval"
                      (prin1-to-string
                       '(progn
                          (require 'warnings)
                          (display-warning '(files missing-lexbind-cookie "x.el")
                                           "cookie")
                          (display-warning 'other "kept")
                          (prin1 (list native-comp-async-report-warnings-errors
                                       (with-current-buffer "*Warnings*"
                                         (buffer-string)))))))))
      (let ((result (car (read-from-string (buffer-string)))))
        (should-not (car result))
        (should (string-match-p "kept" (cadr result)))
        (should-not (string-match-p "cookie" (cadr result)))))))

(ert-deftest init-base-no-vc-polling ()
  "Auto-revert polling does not run git every second."
  (should-not (default-value 'auto-revert-check-vc-info)))

(ert-deftest init-base-truncates-code-lines ()
  "Code and config buffers truncate long lines; prose wraps."
  (with-temp-buffer
    (emacs-lisp-mode)
    (should truncate-lines))
  (with-temp-buffer
    (conf-unix-mode)
    (should truncate-lines))
  (when (fboundp 'toml-ts-mode)
    (with-temp-buffer
      ;; Hooks run even when the grammar is missing, as long as nothing asks
      ;; to install it (a checkout without tree-sitter/, such as a worktree).
      (let ((treesit-auto-install-grammar nil))
        (ignore-errors (toml-ts-mode)))
      (should truncate-lines)
      (should-not visual-line-mode)))
  (with-temp-buffer
    (text-mode)
    (should-not truncate-lines)
    (should visual-line-mode)))

(ert-deftest init-base-sis-english-source ()
  "The English source is whichever layout this Mac has enabled."
  (should (equal (my/sis--english-source
                  "({\"KeyboardLayout ID\" = 252;\n\"KeyboardLayout Name\" = ABC;},
{\"Input Mode\" = \"com.apple.inputmethod.SCIM.Shuangpin\";})")
                 "com.apple.keylayout.ABC"))
  (should (equal (my/sis--english-source
                  "({\"KeyboardLayout ID\" = 0;\n\"KeyboardLayout Name\" = \"U.S.\";})")
                 "com.apple.keylayout.US"))
  (should (equal (my/sis--english-source
                  "({\"KeyboardLayout ID\" = 19;},{\"KeyboardLayout ID\" = 252;})")
                 "com.apple.keylayout.ABC"))
  (should (equal (my/sis--english-source "()") "com.apple.keylayout.US")))

(ert-deftest init-base-sis-waits-for-a-graphical-frame ()
  "A daemon has no graphical frame during init: sis starts with the first."
  (let ((graphic nil) (configured 0)
        (after-make-frame-functions (list #'my/sis--start)))
    (cl-letf (((symbol-function 'display-graphic-p) (lambda (&optional _) graphic))
              ((symbol-function 'executable-find) (lambda (&rest _) "/bin/macism"))
              ((symbol-function 'require) (lambda (&rest _) t))
              ((symbol-function 'my/sis--configure) (lambda () (cl-incf configured))))
      (let ((system-type 'darwin))
        (run-hook-with-args 'after-make-frame-functions (selected-frame))
        (should (= configured 0))
        (should (memq #'my/sis--start after-make-frame-functions))
        (setq graphic t)
        (run-hook-with-args 'after-make-frame-functions (selected-frame))
        (should (= configured 1))
        (should-not (memq #'my/sis--start after-make-frame-functions))))))

(ert-deftest init-base-sis-agent-prefixes ()
  "Keep prefix switching available in editable star-named conversations."
  (skip-unless (require 'sis nil t))
  (with-temp-buffer
    (rename-buffer "*sis-agent-test*" t)
    (should (sis--prefix-override-buffer-disable-p))
    (setq-local sis--prefix-override-map-enable nil)
    (my/sis-enable-agent-prefixes)
    (should-not (sis--prefix-override-buffer-disable-p))
    (should-not (local-variable-p 'sis--prefix-override-map-enable))))

(ert-deftest init-base-sis-prefix-restores-chinese ()
  "Prefix keys use English for a command, then restore the Chinese source."
  (skip-unless (require 'sis nil t))
  ;; Use a fake OS backend: tests must not change the user's input source.
  (dolist (prefix '("C-c" "C-x" "C-h"))
    (with-temp-buffer
      (let* ((source sis-other-source)
             (sis--ism-inited t)
             (sis--ism t)
             (sis-global-respect-mode nil)
             (sis-do-get (lambda () source))
             (sis-do-set (lambda (value) (setq source value)))
             (sis--current nil)
             (sis--previous nil)
             (sis--prefix-override-map-enable t)
             (sis--prefix-handle-stage 'normal)
             (sis--respect-go-english nil)
             (sis--respect-force-restore nil)
             (sis--respect-post-cmd-timer nil)
             (sis--buffer-before-command (current-buffer))
             (sis-prefix-override-buffer-disable-predicates nil)
             (sis--prefix-override-saved-bindings nil)
             (input-decode-map (copy-keymap input-decode-map)))
        (unwind-protect
            (progn
              (sis--prefix-override-install)
              (should (equal (funcall (lookup-key input-decode-map (kbd prefix)))
                             (vconcat (kbd prefix))))
              (should (equal source sis-english-source))
              (should (eq sis--for-buffer 'other))
              (should sis--for-buffer-locked)
              (sis--respect-post-command-handler)
              (should (timerp sis--respect-post-cmd-timer))
              (cancel-timer sis--respect-post-cmd-timer)
              (sis--respect-post-cmd-timer-fn)
              (should (equal source sis-other-source))
              (should-not sis--for-buffer-locked)
              (should (eq sis--prefix-handle-stage 'normal)))
          (when (timerp sis--respect-post-cmd-timer)
            (cancel-timer sis--respect-post-cmd-timer)))))))

(defmacro init-base-test--with-input-window (&rest body)
  "Run BODY with a fake OS input backend and a displayed editing buffer."
  (declare (indent 0))
  `(progn
     (skip-unless (require 'sis nil t))
     (save-window-excursion
       (let* ((test-window (selected-window))
              (saved-source (window-parameter test-window 'my/sis-source)))
         (unwind-protect
             (with-temp-buffer
               (let* ((input-source sis-english-source)
                      (sis--ism-inited t)
                      (sis--ism t)
                      (sis-global-respect-mode t)
                      (sis-do-get (lambda () input-source))
                      (sis-do-set (lambda (value) (setq input-source value)))
                      (sis--current 'english)
                      (sis--previous nil)
                      (sis-change-hook '(my/sis--remember-source))
                      (evil-mode nil)
                      (my/sis--window test-window)
                      (my/sis--temporary nil))
                 (switch-to-buffer (current-buffer))
                 (setq-local evil-local-mode nil
                             sis--for-buffer-locked nil)
                 (set-window-parameter test-window 'my/sis-source nil)
                 ,@body))
           (when (window-live-p test-window)
             (set-window-parameter test-window 'my/sis-source saved-source)))))))

(ert-deftest init-base-sis-insert-source-roundtrip ()
  "Both Chinese and English survive a trip through Evil normal state."
  (init-base-test--with-input-window
    (setq-local evil-local-mode t evil-state 'insert)
    (dolist (language '(other english))
      ;; No polling first: Escape must capture the actual, latest OS source.
      (setq input-source (if (eq language 'other)
                             sis-other-source sis-english-source))
      (my/sis--leave-insert)
      (should (eq (window-parameter nil 'my/sis-source) language))
      (should (equal input-source sis-english-source))
      (setq evil-state 'normal)
      (my/sis--restore-window)
      (should (eq (window-parameter nil 'my/sis-source) language))
      (should (equal input-source sis-english-source))
      (setq evil-state 'insert)
      (my/sis--enter-insert)
      (should (equal input-source (if (eq language 'other)
                                     sis-other-source sis-english-source))))))

(ert-deftest init-base-sis-independent-windows ()
  "Two windows showing the same buffer keep independent source preferences."
  (init-base-test--with-input-window
    (let* ((left (selected-window))
           (right (split-window-right)))
      (set-window-buffer right (current-buffer))
      ;; Switch the IME and immediately click another window, before polling.
      (setq input-source sis-other-source)
      (select-window right)
      (my/sis--window-change (selected-frame))
      (should (eq (window-parameter left 'my/sis-source) 'other))
      (should (equal input-source sis-english-source))
      (select-window left)
      ;; A sis post-command restore can run before the redisplay window hook.
      (my/sis--restore-buffer #'ignore)
      (should (equal input-source sis-other-source))
      (should (eq (window-parameter right 'my/sis-source) 'english))
      (select-window right)
      (my/sis--window-change (selected-frame))
      (should (equal input-source sis-english-source))
      (select-window left)
      (my/sis--window-change (selected-frame))
      (should (equal input-source sis-other-source)))))

(ert-deftest init-base-sis-window-survives-buffer-switch ()
  "The input preference belongs to the window, even when its buffer changes."
  (init-base-test--with-input-window
    (setq input-source sis-other-source)
    (sis--get)
    (with-temp-buffer
      (setq-local evil-local-mode nil sis--for-buffer-locked nil)
      (set-window-buffer (selected-window) (current-buffer))
      (setq input-source sis-english-source)
      (my/sis--restore-buffer #'ignore)
      (should (equal input-source sis-other-source)))))

(ert-deftest init-base-sis-prefix-preserves-window-source ()
  "Temporary prefix English cannot replace the remembered editing source."
  (init-base-test--with-input-window
    (setq-local evil-local-mode t evil-state 'insert)
    (setq input-source sis-other-source)
    (sis--get)
    (let ((sis--prefix-override-map-enable t)
          (sis--prefix-handle-stage 'normal))
      (funcall (sis--prefix-override-make-translation (kbd "C-x")))
      (should (equal input-source sis-english-source))
      (should (eq (window-parameter nil 'my/sis-source) 'other))
      (my/sis--restore-buffer #'ignore)
      (should (equal input-source sis-other-source))
      ;; Escape during a prefix must not save its temporary English source.
      (setq sis--prefix-handle-stage 'normal)
      (funcall (sis--prefix-override-make-translation (kbd "C-c")))
      (my/sis--leave-insert)
      (setq evil-state 'normal)
      (my/sis--restore-window)
      (should (equal input-source sis-english-source))
      (setq evil-state 'insert)
      (my/sis--enter-insert)
      (should (equal input-source sis-other-source)))))

(ert-deftest init-base-sis-minibuffer-preserves-source ()
  "A quick IME change before M-x survives the minibuffer's English source."
  (init-base-test--with-input-window
    (setq input-source sis-other-source)
    ;; Simulate minibuffer entry without polling the source change first.
    (with-current-buffer (window-buffer (minibuffer-window))
      (let ((sis--for-buffer-locked nil)
            (sis--for-buffer nil))
        (my/sis--before-minibuffer)
        (sis--minibuffer-setup-handler)))
    (should (equal input-source sis-english-source))
    (should (eq (window-parameter nil 'my/sis-source) 'other))
    (my/sis--restore-buffer #'ignore)
    (should (equal input-source sis-other-source))))

(ert-deftest init-base-sis-quick-request-minibuffer-chinese ()
  "A quick agent request is read in Chinese; other minibuffers in English."
  (init-base-test--with-input-window
    (let ((sis-respect-minibuffer-triggers nil))
      (my/sis--add-minibuffer-triggers)
      ;; Configuring again on reload keeps one trigger per command.
      (my/sis--add-minibuffer-triggers)
      (should (= 1 (length sis-respect-minibuffer-triggers)))
      (with-current-buffer (window-buffer (minibuffer-window))
        (let ((sis--for-buffer-locked nil)
              (sis--for-buffer nil))
          (let ((this-command 'agent-session-quick))
            (sis--minibuffer-setup-handler))
          (should (equal input-source sis-other-source))
          (let ((this-command 'execute-extended-command))
            (sis--minibuffer-setup-handler))
          (should (equal input-source sis-english-source)))))))

(ert-deftest init-base-sis-evil-transitions ()
  "Real Evil state hooks preserve Chinese through normal and replace states."
  (skip-unless (require 'evil nil t))
  (init-base-test--with-input-window
    (let ((evil-insert-state-entry-hook
           (copy-sequence evil-insert-state-entry-hook))
          (evil-insert-state-exit-hook
           (copy-sequence evil-insert-state-exit-hook))
          (evil-replace-state-entry-hook
           (copy-sequence evil-replace-state-entry-hook))
          (evil-replace-state-exit-hook
           (copy-sequence evil-replace-state-exit-hook)))
      (my/sis--setup-evil)
      (evil-local-mode 1)
      (evil-insert-state)
      (setq input-source sis-other-source)
      (evil-normal-state)
      (should (equal input-source sis-english-source))
      (should (eq (window-parameter nil 'my/sis-source) 'other))
      (evil-insert-state)
      (should (equal input-source sis-other-source))
      (evil-normal-state)
      (evil-replace-state)
      (should (equal input-source sis-other-source))
      (evil-normal-state)
      (should (equal input-source sis-english-source))
      (evil-insert-state)
      (should (equal input-source sis-other-source)))))

(ert-deftest init-base-magit-blame-toggle ()
  "The blame command starts magit-blame, and quits it once it is on."
  (let (called)
    (cl-letf (((symbol-function 'magit-blame-addition)
               (lambda () (interactive) (push 'addition called)))
              ((symbol-function 'magit-blame-quit)
               (lambda () (interactive) (push 'quit called))))
      (with-temp-buffer
        (my/magit-blame-toggle)
        (setq-local magit-blame-mode t)
        (my/magit-blame-toggle)))
    (should (equal (nreverse called) '(addition quit)))))

(ert-deftest init-base-evil-git-leader ()
  "SPC g is a git prefix: g opens magit, b toggles blame."
  (skip-unless (featurep 'init-evil))
  (with-temp-buffer
    (evil-local-mode 1)
    (evil-normal-state)
    (should (eq (key-binding (kbd "SPC g g")) 'magit-status))
    (should (eq (key-binding (kbd "SPC g b")) 'my/magit-blame-toggle))))

(ert-deftest init-base-evil-leader-in-magit ()
  "The leader wins over magit's SPC in blamed files and magit buffers."
  (skip-unless (featurep 'init-evil))
  (require 'magit)
  (require 'magit-blame)
  (with-temp-buffer
    (evil-local-mode 1)
    (magit-blame-read-only-mode 1)
    (evil-normal-state)
    (should (eq (key-binding (kbd "SPC b")) 'consult-buffer))
    (should (eq (key-binding (kbd "RET")) 'magit-show-commit)))
  (with-temp-buffer
    (magit-status-mode)
    (evil-normal-state)
    (should (eq (key-binding (kbd "SPC b")) 'consult-buffer))
    (should (eq (key-binding (kbd "S-SPC")) 'magit-diff-show-or-scroll-up))))

(provide 'init-base-test)
;;; init-base-test.el ends here
