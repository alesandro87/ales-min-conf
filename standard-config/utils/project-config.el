;;; project-config.el --- Progetti con project.el (integrato) -*- lexical-binding: t; -*-

;;; Commentary:
;; La radice è il repository git.  Un sottomodulo fa parte del progetto
;; che lo include, con due limiti: un solo livello (in A → B → C, da C
;; si ottiene B) e solo con il `.git' come file, il formato attuale (i
;; vecchi sottomoduli con `.git' directory restano progetti separati).
;; La stessa radice la usano consult, eglot (un solo clangd per
;; superprogetto, entro questi limiti).
;;
;; `.project-root' segna una radice anche senza git: vale il marcatore
;; più vicino al file, quindi in una sottodirectory di un repository (o
;; di un sottomodulo) crea un progetto separato.
;;
;;   C-c p C-f  `consult-fd'      - nomi di file nel progetto (serve `fd';
;;                                  senza: `consult-find', non su Windows)
;;   C-c p C-s  `my/project-search' - testo nel progetto: `consult-ripgrep'
;;                                  se c'è `rg', altrimenti `consult-grep'
;;   (con C-u davanti si sceglie la directory di partenza)

;;; Code:

(declare-function consult-find "consult" (&optional dir initial))
(declare-function consult-ripgrep "consult" (&optional dir initial))
(declare-function consult-grep "consult" (&optional dir initial))
(declare-function consult-fd "consult" (&optional dir initial))

(use-package project
  :ensure nil
  :custom
  (project-vc-merge-submodules t)       ; il default, esplicito
  (project-vc-extra-root-markers '(".project-root")))

;; `fd' se c'è; su Windows `find' è System32\find.exe (cerca testo, non
;; file), quindi senza `fd' il tasto resta libero.
(cond ((or (executable-find "fd") (executable-find "fdfind"))
       (global-set-key (kbd "C-c p C-f") #'consult-fd))
      ((not (my/is-windows-p))
       (global-set-key (kbd "C-c p C-f") #'consult-find)))

(defun my/project-search (&optional dir initial)
  "Cerca testo nel progetto: `consult-ripgrep' se c'è rg, altrimenti
`consult-grep'.  Il programma si cerca sull'host di `default-directory'
(anche via TRAMP); con \\[universal-argument] si sceglie la directory.
Limite: il programma si sceglie prima della directory, quindi se con
\\[universal-argument] la directory sta su un altro host può mancare lì."
  (interactive "P")
  (cond ((executable-find "rg" t) (consult-ripgrep dir initial))
        ((executable-find "grep" t) (consult-grep dir initial))
        (t (user-error "Né rg né grep trovati"))))

(global-set-key (kbd "C-c p C-s") #'my/project-search)

(provide 'project-config)

;;; project-config.el ends here
