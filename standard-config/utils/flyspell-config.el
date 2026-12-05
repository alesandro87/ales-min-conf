;;; flyspell-config.el -*- lexical-binding: t; -*-
;; Controllo ortografico nei buffer Org, con hunspell e il dizionario
;; it_IT.  Senza hunspell, o senza il dizionario, flyspell-mode darebbe
;; errore all'apertura di ogni file Org: in quel caso resta spento.

(defvar my/flyspell--dict-checked nil
  "(DIZIONARIO . OK): esito dell'ultimo controllo di `ispell-dictionary'.")

(declare-function ispell-valid-dictionary-list "ispell" ())

(defun my/flyspell--dict-ok-p ()
  "Non nil se hunspell ha il dizionario `ispell-dictionary'.
Il controllo è sincrono e si rifà solo se il dizionario cambia: un
dizionario installato a sessione aperta si vede riavviando Emacs."
  (unless (equal (car my/flyspell--dict-checked) ispell-dictionary)
    (let ((ok (condition-case nil
                  (progn (require 'ispell)
                         (and (member ispell-dictionary
                                      (ispell-valid-dictionary-list))
                              t))
                (error nil))))
      (unless ok
        (message "flyspell-config: dizionario %s non trovato, controllo ortografico disattivato"
                 ispell-dictionary))
      (setq my/flyspell--dict-checked (cons ispell-dictionary ok))))
  (cdr my/flyspell--dict-checked))

(defun my/flyspell-org-setup ()
  "Attiva flyspell nei buffer Org se c'è il dizionario."
  (when (my/flyspell--dict-ok-p)
    (flyspell-mode 1)))

(if (executable-find "hunspell")
    (progn
      (setq ispell-program-name "hunspell")
      (setq ispell-dictionary "it_IT")
      (add-hook 'org-mode-hook #'my/flyspell-org-setup))
  (message "flyspell-config: hunspell non trovato, controllo ortografico disattivato"))

(provide 'flyspell-config)
