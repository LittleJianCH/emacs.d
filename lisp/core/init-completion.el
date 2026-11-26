;;; init-completion.el --- Completion and search -*- lexical-binding: t; -*-

(use-package vertico
  :ensure t
  :demand t
  :custom (vertico-cycle t)
  :config (vertico-mode 1))

(use-package orderless
  :ensure t
  :demand t
  :custom
  (completion-styles '(orderless basic))
  (completion-category-defaults nil)
  (completion-category-overrides '((file (styles partial-completion orderless)))))

(use-package marginalia
  :ensure t
  :demand t
  :config (marginalia-mode 1))

(use-package consult
  :ensure t
  :bind (("C-s" . consult-line)
         ("C-x b" . consult-buffer)
         ("C-x 4 b" . consult-buffer-other-window)
         ("M-y" . consult-yank-pop)
         ("M-g g" . consult-goto-line)
         ("M-g i" . consult-imenu)
         ("M-g f" . consult-flymake)
         ("C-c r" . consult-ripgrep)
         ("C-c f" . consult-recent-file))
  :init
  (setq xref-show-xrefs-function #'consult-xref
        xref-show-definitions-function #'consult-xref))

(use-package embark
  :ensure t
  :bind (("C-." . embark-act)
         ("C-h B" . embark-bindings)))

(use-package embark-consult
  :ensure t
  :after (embark consult))

(use-package corfu
  :ensure t
  :demand t
  :custom
  (corfu-auto t)
  (corfu-auto-delay 0.2)
  (corfu-auto-prefix 2)
  (corfu-cycle t)
  :config
  (global-corfu-mode 1)
  (corfu-history-mode 1)
  (corfu-popupinfo-mode 1))

(defun my/cape-dabbrev-english ()
  "Complete with dabbrev only after an English word (at least 3 letters).
Chinese has no spaces between words, so dabbrev treats a whole run of
Chinese characters as one word and produces messy candidates; skip it
there.  Only pure-ASCII candidates are kept."
  (when (and (looking-back "\\(?:^\\|[^[:alnum:]_]\\)[A-Za-z][A-Za-z0-9_-]\\{2,\\}"
                           (line-beginning-position))
             (require 'cape nil t))
    (funcall (cape-capf-predicate #'cape-dabbrev
                                  (lambda (candidate) (string-match-p "\\`[[:ascii:]]+\\'" candidate))))))

(use-package cape
  :ensure t
  :init
  (add-hook 'completion-at-point-functions #'cape-file)
  (add-hook 'completion-at-point-functions #'my/cape-dabbrev-english 90))

(provide 'init-completion)
;;; init-completion.el ends here
