;;; init-ui.el --- Theme, fonts, windows -*- lexical-binding: t; -*-

;; Nano-style light / dark themes, following the macOS appearance.  The look
;; is modeled on rougier/nano-emacs; see the credits in init-theme.el.
(require 'init-theme)

;;; Fonts: pick the first installed candidate
;;
;; Best is one font whose CJK glyphs are exactly two Latin columns wide: then
;; tables and other aligned text stay straight.  Otherwise a Latin monospace
;; font is paired with a separate CJK font, and every CJK character drifts
;; (Menlo with PingFang SC: 8px Latin, 14px CJK instead of 16px).

(defconst my/aligned-fonts
  '(("Sarasa Term SC" . 160) ("Sarasa Mono SC" . 160)
    ("Maple Mono Normal NL NF CN" . 140) ("Maple Mono NF CN" . 140)
    ("Maple Mono CN" . 140))
  "Fonts with CJK glyphs exactly two Latin columns wide, preferred first.
Each comes with its height.  Sarasa's Latin glyphs are half its size
wide, so it needs an even pixel size: at 15 they would be 7.5px, which
Emacs rounds, and the alignment breaks again.  At 16 they are 8px, as
wide as Menlo at 14.")

(defun my/first-font (fonts)
  "Return the first font family in FONTS that is installed."
  (seq-find (lambda (f) (find-font (font-spec :family f))) fonts))

(defun my/setup-fonts (&optional frame)
  "Set up the monospace and CJK fonts for FRAME.
An installed font of `my/aligned-fonts' serves both Latin and CJK text."
  (unless (frame-parent (or frame (selected-frame)))
    (with-selected-frame (or frame (selected-frame))
      (when (display-graphic-p)
        (let* ((aligned (my/first-font (mapcar #'car my/aligned-fonts)))
               (mono (or aligned
                         (my/first-font '("JetBrains Mono" "Roboto Mono" "SF Mono"
                                          "Iosevka" "Fira Code" "Menlo"))))
               (cjk (or aligned
                        (my/first-font '("LXGW WenKai Mono" "PingFang SC"
                                         "Hiragino Sans GB")))))
          (when mono
            (set-face-attribute 'default nil :family mono
                                :height (alist-get aligned my/aligned-fonts 140 nil #'equal))
            (set-face-attribute 'fixed-pitch nil :family mono))
          (when cjk
            (dolist (charset '(han cjk-misc bopomofo kana))
              (set-fontset-font t charset (font-spec :family cjk)))))
        (when (eq system-type 'darwin)
          (set-fontset-font t 'emoji (font-spec :family "Apple Color Emoji")
                            nil 'prepend))))))

(if (daemonp)
    (add-hook 'after-make-frame-functions #'my/setup-fonts)
  (my/setup-fonts))

;;; Layout: wide margins, windows separated by space (after nano-layout.el)

;; The frame margin itself is set in early-init.el, before the first frame;
;; this keeps reloads and frames made later in line.
(defconst my/frame-margin 24 "Pixels between the frame edge and its windows.")
(dolist (frame (frame-list))
  (unless (frame-parent frame)
    (set-frame-parameter frame 'internal-border-width my/frame-margin)))

;; Side-by-side windows get a gap as wide as the margin; the theme draws the
;; dividers in the background color.  Stacked windows are separated by their
;; mode lines.
(setq window-divider-default-right-width my/frame-margin
      window-divider-default-places 'right-only)
(window-divider-mode 1)

;; The title bar is transparent; show just the buffer name, without the icon.
(setq frame-title-format '("%b")
      ns-use-proxy-icon nil)

;; Underlines sit at the descent line instead of crossing descenders.
(setq x-underline-at-descent-line t)

;;; Status line: nano's header line (nano-modeline.el), kept at the bottom
;;
;;   [N] init-ui.el  Elisp · main                       eglot  12:4
;;
;; The selected window's line is a colored band (blue in the light theme,
;; purple in the dark one), so it is clear where the cursor is; the others
;; are grey.
;; The tag shows the evil state (or RW / RO without evil); its color is the
;; buffer state: plain when clean, popout when modified, dim when read-only.

(defvar flymake-mode-line-counters)
(defvar evil-mode-line-format)

(defun my/mode-line-tag ()
  "Status tag of the current buffer for the mode line."
  (let ((label (if (bound-and-true-p evil-local-mode)
                   (pcase (bound-and-true-p evil-state)
                     ('normal "N") ('insert "I") ('visual "V") ('replace "R")
                     ('operator "O") ('motion "M") ('emacs "E") (_ "·"))
                 (cond (buffer-read-only "RO")
                       ((and (buffer-file-name) (buffer-modified-p)) "**")
                       (t "RW")))))
    (propertize label 'face
                (cond ((not (mode-line-window-selected-p)) 'my/nano-tag-inactive)
                      (buffer-read-only 'my/nano-tag-read-only)
                      ((and (buffer-file-name) (buffer-modified-p))
                       'my/nano-tag-modified)
                      (t 'my/nano-tag)))))

(defun my/mode-line-dim ()
  "Face of secondary mode-line text: a lighter accent on the selected band."
  (if (mode-line-window-selected-p) 'my/nano-on-accent-dim 'shadow))

(defun my/mode-line-info ()
  "Secondary mode-line text: major mode, VC branch, diagnostics."
  (let ((parts (list (format-mode-line mode-name))))
    (when (and vc-mode (stringp vc-mode))
      (push (replace-regexp-in-string "\\` *[A-Za-z]+[-:@!?]" ""
                                      (substring-no-properties vc-mode))
            parts))
    (when (bound-and-true-p flymake-mode)
      ;; Only when there is something to report: "[0 0]" is noise.
      (let ((counters (string-trim (format-mode-line flymake-mode-line-counters))))
        (when (string-match-p "[1-9]" counters) (push counters parts))))
    (propertize (string-join (nreverse parts) " · ") 'face (my/mode-line-dim))))

(setq-default
 mode-line-format
 '("%e" " "
   (:eval (my/mode-line-tag))
   " "
   (:eval (propertize (buffer-name) 'face
                      (if (mode-line-window-selected-p) 'mode-line-buffer-id 'bold)))
   "  "
   (:eval (my/mode-line-info))
   mode-line-process
   mode-line-format-right-align
   (:eval (propertize (string-trim (format-mode-line mode-line-misc-info))
                      'face (my/mode-line-dim)))
   "  "
   (:eval (propertize (format-mode-line "%l:%c") 'face (my/mode-line-dim)))
   "  "))

;; evil's own <N> tag is replaced by the status tag.
(setq evil-mode-line-format nil)

;; Buffers with their own mode line (agent sessions) keep it, but its colors
;; would be unreadable on the accent band: the selected window draws it in
;; the band's colors.

(defun my/mode-line-plain-when-selected (format)
  "FORMAT as mode-line text, without its faces in the selected window.
Clickable parts keep working; only the colors go."
  (let ((text (format-mode-line format)))
    (when (mode-line-window-selected-p)
      (remove-list-of-text-properties 0 (length text) '(face) text))
    text))

(defun my/mode-line-plain-on-band ()
  "Make this buffer's own mode line readable on the selected window's band."
  (unless (eq (car-safe (cadr (car-safe mode-line-format)))
              'my/mode-line-plain-when-selected)
    (setq mode-line-format
          `((:eval (my/mode-line-plain-when-selected ',mode-line-format))))))

(add-hook 'agent-session-mode-hook #'my/mode-line-plain-on-band)

;;; Side panels: a tinted background sets them apart from the editing area

(defun my/nano-sidebar ()
  "Draw this buffer as a side panel: tinted, without a mode line.
A panel's status line would only repeat its buffer name."
  (face-remap-add-relative 'default 'my/nano-sidebar)
  (face-remap-add-relative 'fringe 'my/nano-sidebar)
  (setq mode-line-format nil))

(add-hook 'agent-session-list-mode-hook #'my/nano-sidebar)
(add-hook 'agent-review-nav-mode-hook #'my/nano-sidebar)

;;; Documentation popups (eldoc-box, when used): a padded card

(defvar eldoc-box-frame-parameters)

(defun my/eldoc-box-show-top (&rest _)
  "Show the selected popup window from its first line, unscrolled.
Its lines have different heights (hidden code fences, short separators),
and redisplay left the window scrolled up a few pixels, which cut off the
top of the first line."
  (let ((window (frame-selected-window)))
    (set-window-start window (with-current-buffer (window-buffer window) (point-min)) t)
    (set-window-vscroll window 0 t)))

(with-eval-after-load 'eldoc-box
  ;; The theme draws the border in the card's own color, so the border is
  ;; padding; the left fringe is a character wide, the right one matches.
  (setf (alist-get 'internal-border-width eldoc-box-frame-parameters) 10
        (alist-get 'right-fringe eldoc-box-frame-parameters) 8)
  ;; Runs with the popup's frame selected, once it has its size.
  (add-hook 'eldoc-box-frame-hook #'my/eldoc-box-show-top))

;;; Interaction details

(defun my/ui--setup-graphic (&optional frame)
  "Enable precision scrolling once a top-level graphical FRAME is available."
  (when (and (display-graphic-p frame)
             (not (frame-parent (or frame (selected-frame)))))
    (pixel-scroll-precision-mode 1)
    (remove-hook 'after-make-frame-functions #'my/ui--setup-graphic)))

(defun my/ui--init-graphic ()
  "Set up graphical interaction now or when the daemon gets a GUI frame."
  (if (and (daemonp) (not (display-graphic-p)))
      (add-hook 'after-make-frame-functions #'my/ui--setup-graphic)
    (my/ui--setup-graphic)))

(my/ui--init-graphic)
(blink-cursor-mode -1)
(setq-default cursor-in-non-selected-windows nil)

;; Line numbers: no jitter while scrolling past line 99, 999, ...
(setq-default display-line-numbers-width 3
              display-line-numbers-grow-only t)

;; Side-by-side splits suit a "code | agent" layout better than stacked ones.
(setq split-width-threshold 140
      split-height-threshold nil
      window-combination-resize t)

;; C-c <left> / C-c <right> undo / redo window layout changes.
(winner-mode 1)
(keymap-global-set "M-o" #'other-window)

(use-package which-key
  :demand t
  :custom (which-key-idle-delay 0.4)
  :config (which-key-mode 1))

(provide 'init-ui)
;;; init-ui.el ends here
