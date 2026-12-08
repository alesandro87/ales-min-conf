;;; eshell-config.el --- Eshell: apertura, pannello, cronologia -*- lexical-binding: t; -*-

;;; Commentary:
;; Eshell è la shell dentro Emacs (vterm non c'è più) e l'unica che
;; funziona anche su Windows: qui solo funzioni integrate.
;;
;;   C-c e      `my/eshell-here' - eshell nella directory del buffer
;;              corrente (la riusa con cd se è libera); da una eshell
;;              la nasconde (la sessione resta); con C-u ne apre una
;;              nuova, con M-2 usa *eshell*<2>
;;   C-x p e    `project-eshell' - eshell nella radice del progetto
;;   M-r        `consult-history' - cerca nella cronologia
;;   C-l        `my/eshell-clear' - cancella l'output, come nel terminale
;;              (C-l non è più `recenter-top-bottom' in eshell)
;;
;; Le eshell si aprono in un pannello in basso, non al posto del buffer
;; (se la finestra non si può dividere, Emacs ne riusa una esistente).
;; La cronologia si salva dopo ogni comando aggiungendo solo le voci
;; nuove: più eshell aperte non si sovrascrivono (il file però cresce).
;; Pager: `cat' in eshell e M-x shell, dove `less' non funziona (solo
;; se `cat' c'è: su Windows di solito no; `core.pager' di git vince).
;; TERM=dumb-emacs-ansi nelle eshell (solo se la sua voce terminfo c'è):
;; terminale "stupido", senza movimenti del cursore, ma con i colori
;; ANSI, così git e gli altri programmi con colori "auto" colorano.
;; L'editor di git (commit, rebase -i...) lo gestisce magit-config.el.
;; Prompt: quello standard più il branch git tra parentesi, letto da
;; .git/HEAD senza lanciare git (hash corto se HEAD è staccato; niente
;; nelle directory remote).

;;; Code:

(declare-function eshell-send-input "esh-mode")
(declare-function eshell-write-history "em-hist")
(declare-function eshell-truncate-buffer "esh-mode")
(declare-function text-property-search-backward "text-property-search")
(declare-function prop-match-beginning "text-property-search")
(defvar eshell-last-output-end)
(defvar eshell-last-output-block-begin)
(defvar eshell-mode-map)
(defvar eshell-foreground-command)
(defvar eshell-hist-mode-map)
(declare-function eshell/pwd "em-dirs")
(declare-function eshell-exit-success-p "esh-cmd")
(defvar eshell-last-command-status)

(defun my/eshell--cd (dir)
  "Esegue cd DIR nella eshell corrente, conservando l'input già scritto.
DIR va tra apici singoli, letterale per eshell (backslash compresi);
resta solo l'espansione di `...' di `eshell/cd'."
  (goto-char (point-max))
  (let ((input (buffer-substring-no-properties eshell-last-output-end
                                               (point-max))))
    (delete-region eshell-last-output-end (point-max))
    (unwind-protect
        (progn
          (insert "cd '" (string-replace "'" "''" dir) "'")
          (eshell-send-input))
      (goto-char (point-max))
      (insert input))))

(defun my/eshell-here (&optional new)
  "Eshell nella directory del buffer corrente.
Riusa `*eshell*' e ci fa cd, se non sta eseguendo un comando (in quel
caso lo segnala e non fa il cd).  NEW è il prefisso di `eshell': C-u ne
apre una nuova, M-2 usa *eshell*<2>.  Chiamata da una eshell senza
prefisso, la nasconde."
  (interactive "P")
  (if (and (derived-mode-p 'eshell-mode) (not new))
      (quit-window)
    (let ((dir default-directory))
      (with-current-buffer (eshell new)
        (unless (string= (expand-file-name default-directory)
                         (expand-file-name dir))
          (if eshell-foreground-command
              (message "Eshell occupata: cd in %s non fatto"
                       (abbreviate-file-name dir))
            (my/eshell--cd dir)))))))

(defun my/eshell-clear ()
  "Cancella l'output della eshell, come C-l nel terminale.
Cancella tutto ciò che precede l'ultimo prompt: restano il prompt
\(anche su più righe), l'input già scritto ed eventuale output arrivato
dopo da comandi in background; non tocca la cronologia.  Con un comando
in primo piano in corso non fa nulla e lo segnala."
  (interactive)
  (if eshell-foreground-command
      (message "Eshell occupata: clear non fatto")
    (let ((inhibit-read-only t)
          ;; eshell marca tutto il prompt con il campo `prompt'
          (start (save-excursion
                   (goto-char eshell-last-output-end)
                   (let ((match (text-property-search-backward
                                 'field 'prompt t)))
                     (and match (prop-match-beginning match))))))
      (when start
        (delete-region (point-min) start)))
    ;; è un intero, non un marker: dopo la cancellazione va riallineato
    (setq eshell-last-output-block-begin
          (marker-position eshell-last-output-end))))

(defun my/eshell--save-history ()
  "Aggiunge al file della cronologia i comandi nuovi di questa eshell."
  (when (bound-and-true-p eshell-history-ring)
    (eshell-write-history nil t)))

(defconst my/eshell--term "dumb-emacs-ansi"
  "Valore di TERM nelle eshell: terminale stupido con colori ANSI.")

(defun my/eshell--set-term ()
  "Imposta TERM a `my/eshell--term' solo nella eshell corrente.
Solo se `infocmp' trova la voce terminfo (rispetta TERMINFO e
TERMINFO_DIRS), altrimenti TERM resta quello di Emacs.
In eshell `process-environment' è locale al buffer: `setenv' non tocca
il resto di Emacs."
  ;; directory locale: la eshell può nascere in una directory remota
  (let ((default-directory temporary-file-directory))
    (when (and (executable-find "infocmp")
               (eql 0 (call-process "infocmp" nil nil nil my/eshell--term)))
      (setenv "TERM" my/eshell--term))))

(defun my/eshell--git-branch ()
  "Branch git della directory corrente, o nil se non è in un repo.
Legge HEAD senza lanciare git.  Con HEAD staccato restituisce l'hash
corto; con un HEAD che non punta a un branch né a un hash, nil.
Restituisce nil anche nelle directory remote (sarebbe lento) e con
GIT_DIR impostata (il repo potrebbe essere un altro).  Limite: i repo
bare non vengono riconosciuti."
  (ignore-errors
    (unless (or (file-remote-p default-directory) (getenv "GIT_DIR"))
      (when-let* ((root (locate-dominating-file default-directory ".git"))
                  (dotgit (expand-file-name ".git" root))
                  (gitdir (if (file-directory-p dotgit)
                              dotgit
                            ;; worktree e submodule: ".git" è un file
                            ;; con "gitdir: <percorso>"
                            (with-temp-buffer
                              (insert-file-contents dotgit)
                              (and (looking-at "gitdir: \\(.+\\)$")
                                   (expand-file-name (match-string 1) root)))))
                  (head (expand-file-name "HEAD" gitdir))
                  ((file-readable-p head)))
        (with-temp-buffer
          (insert-file-contents head)
          (cond ((looking-at "ref: refs/heads/\\(.+\\)$") (match-string 1))
                ((looking-at "\\([[:xdigit:]]\\{7\\}\\)[[:xdigit:]]*$")
                 (match-string 1))))))))

(defun my/eshell--prompt ()
  "Prompt standard di Emacs 30 con il branch git tra parentesi."
  (let ((branch (my/eshell--git-branch)))
    (concat (abbreviate-file-name (eshell/pwd))
            (when branch (format " (%s)" branch))
            (unless (eshell-exit-success-p)
              (format " [%d]" eshell-last-command-status))
            (if (= (file-user-uid) 0) " # " " $ "))))

(defun my/eshell--setup ()
  "Setup della eshell: TERM, salvataggio della cronologia e troncamento."
  (my/eshell--set-term)
  (add-hook 'eshell-post-command-hook #'my/eshell--save-history nil t)
  ;; In coda: prima devono girare i filtri standard sull'output intero.
  (add-hook 'eshell-output-filter-functions #'eshell-truncate-buffer t t))

(use-package eshell
  :ensure nil
  :defer t
  :hook (eshell-mode . my/eshell--setup)
  :custom
  (eshell-banner-message "")
  (eshell-history-size 1000)
  (eshell-hist-ignoredups t)
  (eshell-history-append t)             ; Emacs 30
  (eshell-scroll-to-bottom-on-input 'this)
  (eshell-buffer-maximum-lines 4096)    ; come comint in minimal-emacs.d
  (eshell-prompt-function #'my/eshell--prompt)
  :config
  (with-eval-after-load 'esh-mode
    (define-key eshell-mode-map (kbd "C-l") #'my/eshell-clear))
  (with-eval-after-load 'em-hist
    (define-key eshell-hist-mode-map (kbd "M-r") #'consult-history)))

;; Il buffer non è ancora in eshell-mode quando `eshell' lo mostra: si
;; riconosce dal nome (*eshell*, *eshell*<2>, *progetto-eshell*).
(add-to-list 'display-buffer-alist
             '("\\`\\*\\(?:.*-\\)?eshell\\*\\(?:<[0-9]+>\\)?\\'"
               (display-buffer-reuse-window display-buffer-at-bottom)
               (window-height . 0.3)))

;; PAGER=cat ai programmi lanciati da eshell e da tutti i buffer comint
;; (M-x shell, run-python, gdb, sql...): lì `less' non funziona.
(use-package comint
  :ensure nil
  :defer t
  :if (executable-find "cat")
  :custom
  (comint-pager "cat"))

(global-set-key (kbd "C-c e") #'my/eshell-here)

(provide 'eshell-config)

;;; eshell-config.el ends here
