;;; magit-config.el --- Git: Magit ed editor dei messaggi nelle shell -*- lexical-binding: t; -*-

;;; Commentary:
;; Interfaccia a git; serve `git' nel PATH (su Windows: Git for Windows),
;; senza `git' il modulo resta spento.
;; C-x g lo lega già Magit (`magit-define-global-key-bindings'): qui è
;; solo esplicito.
;; Nelle shell dentro Emacs (shell, eshell) i comandi git che aprono un
;; editor (commit, merge, tag -a, rebase -i...) aprono il messaggio in un
;; buffer di questo Emacs invece che in nano/emacs annidati: C-c C-c
;; conferma, C-c C-k annulla.  Si esporta solo GIT_EDITOR, e solo in
;; quelle shell: fuori da Emacs git usa l'editor configurato.  Se è
;; impostato `sequence.editor' (o GIT_SEQUENCE_EDITOR), rebase -i usa
;; quello per la lista dei commit.
;; Spento su Windows: with-editor usa uno "sleeping editor" che richiede
;; `sh', `sleep' e `kill' con i segnali USR1/USR2; se il `kill' fallisce
;; git resta in attesa.

;;; Code:

(use-package magit
  :ensure t
  :if (executable-find "git")
  :bind (("C-x g" . magit-status)))

(use-package with-editor
  :ensure t
  :if (and (executable-find "git") (not (my/is-windows-p)))
  :defer t
  :init
  (defun my/git-editor-setup ()
    "Fa aprire a git i messaggi in un buffer di questo Emacs.
Esporta GIT_EDITOR solo nella shell corrente, tramite lo sleeping
editor di with-editor (niente server, niente emacsclient).  Carica
`git-commit' (parte di Magit, non autocaricato) per avere
`git-commit-mode' anche se Magit non è ancora stato aperto."
    (require 'git-commit nil t)
    (with-editor-export-git-editor))
  (add-hook 'shell-mode-hook #'my/git-editor-setup)
  (add-hook 'eshell-mode-hook #'my/git-editor-setup))

(provide 'magit-config)

;;; magit-config.el ends here
