;;; emacal-export.el --- Export dated org agenda entries as JSON -*- lexical-binding: t; -*-
;;
;; emacs -Q --batch -l emacal-export.el [OUTFILE]
;; Bundled into the app; the app runs it on every org change.
;; Without OUTFILE, JSON goes to stdout.

(require 'org)
(require 'org-agenda)
(require 'org-habit)

;; The app passes the org folder in EMACAL_ORG_DIRECTORY. By default
;; every .org file directly in it is read. ~/.config/emacal/init.el, if
;; present, is loaded afterwards to override any of these (set
;; emacal-files to a list of names, or org-todo-keywords).
(defvar emacal-org-directory
  (file-name-as-directory
   (expand-file-name (or (getenv "EMACAL_ORG_DIRECTORY") "~/org"))))
(defvar emacal-files nil)
(defvar emacal-done-keywords '("DONE" "CANCELED" "CANCELLED" "KILL"))

(defvar emacal-days-back 62)
(defvar emacal-days-forward 366)

(setq ;; Only each entry's own date: no "deadline in N days" echoes.
      org-deadline-warning-days 0
      org-agenda-skip-deadline-prewarning-if-scheduled t
      org-habit-show-all-today t)

(let ((config (expand-file-name "~/.config/emacal/init.el")))
  (when (file-readable-p config)
    (load config nil t)))

(setq org-agenda-files
      (seq-filter #'file-exists-p
                  (if emacal-files
                      (mapcar (lambda (f) (expand-file-name f emacal-org-directory))
                              emacal-files)
                    (and (file-directory-p emacal-org-directory)
                         (directory-files emacal-org-directory t "\\`[^.#].*\\.org\\'")))))

(defun emacal--plain (s)
  "Strip org links and text properties from S."
  (let ((s (substring-no-properties (or s ""))))
    (setq s (replace-regexp-in-string
             "\\[\\[\\(?:[^]]*\\)\\]\\[\\([^]]*\\)\\]\\]" "\\1" s))
    (setq s (replace-regexp-in-string "\\[\\[\\([^]]*\\)\\]\\]" "\\1" s))
    (string-trim s)))

(defun emacal--dedent (s)
  (let* ((lines (split-string s "\n"))
         (indents (delq nil (mapcar (lambda (l)
                                      (unless (string-blank-p l)
                                        (string-match "^[ \t]*" l)
                                        (match-end 0)))
                                    lines)))
         (n (if indents (apply #'min indents) 0)))
    (mapconcat (lambda (l) (if (> (length l) n) (substring l n) (string-trim-left l)))
               lines "\n")))

(defun emacal--body ()
  "Text directly under the heading at point, without planning lines,
drawers, clock lines or subheadings."
  (save-excursion
    (org-back-to-heading t)
    (let ((end (save-excursion (outline-next-heading) (point))))
      (org-end-of-meta-data t)
      (let ((s (buffer-substring-no-properties (min (point) end) end)))
        (setq s (replace-regexp-in-string
                 "^[ \t]*:[[:alnum:]_-]+:[ \t]*\n\\(?:.*\n\\)*?[ \t]*:END:[ \t]*\\(?:\n\\|\\'\\)" "" s))
        (setq s (replace-regexp-in-string "^[ \t]*CLOCK:.*\\(?:\n\\|\\'\\)" "" s))
        (setq s (replace-regexp-in-string
                 "^[ \t]*- \\(?:State \"\\|Rescheduled from\\|Not scheduled\\|New deadline\\|Removed deadline\\|Deadline changed\\).*\\(?:\n\\|\\'\\)" "" s))
        (setq s (replace-regexp-in-string "\n\\{3,\\}" "\n\n" s))
        (emacal--plain (emacal--dedent s))))))

(defun emacal--entry (item date)
  (let* ((marker (get-text-property 0 'org-marker item))
         (todo (get-text-property 0 'todo-state item))
         (type (get-text-property 0 'type item))
         (time (get-text-property 0 'time-of-day item))
         heading tags file line body last-repeat priority)
    (when (and marker (marker-buffer marker))
      (org-with-point-at marker
        (setq heading (org-get-heading t t t t)
              tags (org-get-tags nil t)
              file (buffer-file-name)
              line (line-number-at-pos)
              body (emacal--body)
              last-repeat (org-entry-get nil "LAST_REPEAT")
              priority (nth 3 (org-heading-components)))))
    ;; A habit marked DONE goes straight back to TODO with a later
    ;; SCHEDULED date, and org-habit-show-all-today keeps it on today:
    ;; LAST_REPEAT is the only sign it was done that day.
    (when (and (get-text-property 0 'org-habit-p item) last-repeat
               (equal (format "%04d-%02d-%02d" (nth 2 date) (nth 0 date) (nth 1 date))
                      (format-time-string "%F" (org-time-string-to-time last-repeat))))
      (setq todo "DONE"))
    `((date . ,(format "%04d-%02d-%02d" (nth 2 date) (nth 0 date) (nth 1 date)))
      (title . ,(emacal--plain (or heading (get-text-property 0 'txt item))))
      (todo . ,(or todo :null))
      (priority . ,(if priority (char-to-string priority) :null))
      (done . ,(if (and todo (member todo org-done-keywords-for-agenda)) t :false))
      (type . ,(or type :null))
      (time . ,(if time (format "%02d:%02d" (/ time 100) (% time 100)) :null))
      (category . ,(or (get-text-property 0 'org-category item) :null))
      (tags . ,(vconcat tags))
      (habit . ,(if (get-text-property 0 'org-habit-p item) t :false))
      (file . ,(or file :null))
      (line . ,(or line :null))
      (body . ,(if (and body (not (string-empty-p body))) body :null)))))

(defun emacal--undated-todos ()
  "Not-done TODO entries with neither SCHEDULED nor DEADLINE."
  (let (todos)
    (dolist (file org-agenda-files)
      (with-current-buffer (find-file-noselect file)
        (org-map-entries
         (lambda ()
           (unless (or (org-get-scheduled-time (point))
                       (org-get-deadline-time (point)))
             (push `((title . ,(emacal--plain (org-get-heading t t t t)))
                     (todo . ,(org-get-todo-state))
                     (priority . ,(let ((p (nth 3 (org-heading-components)))) (if p (char-to-string p) :null)))
                     (category . ,(or (org-get-category) :null))
                     (file . ,(buffer-file-name))
                     (line . ,(line-number-at-pos))
                     (body . ,(let ((b (emacal--body))) (if (string-empty-p b) :null b))))
                   todos)))
         "/!")))
    (vconcat (nreverse todos))))

(defun emacal-export ()
  (let* ((today (calendar-current-date))
         (start (- (calendar-absolute-from-gregorian today) emacal-days-back))
         (end (+ (calendar-absolute-from-gregorian today) emacal-days-forward))
         (org-agenda-buffer-name "*emacal*")
         entries)
    (org-agenda-prepare-buffers org-agenda-files)
    (setq org-done-keywords-for-agenda emacal-done-keywords)
    (dotimes (i (1+ (- end start)))
      (let ((date (calendar-gregorian-from-absolute (+ start i))))
        (dolist (file org-agenda-files)
          (dolist (item (org-agenda-get-day-entries file date :deadline :scheduled))
            (push (emacal--entry item date) entries)))))
    (json-serialize
     `((generated . ,(format-time-string "%FT%T%z"))
       (entries . ,(vconcat (nreverse entries)))
       (todos . ,(emacal--undated-todos))))))

(let* ((raw (emacal-export))
       (json (if (multibyte-string-p raw) raw (decode-coding-string raw 'utf-8)))
       (out (car command-line-args-left))
       (coding-system-for-write 'utf-8))
  (if out
      (let ((tmp (concat out ".tmp")))
        (write-region json nil tmp nil 'silent)
        (rename-file tmp out t))
    (princ json))
  (kill-emacs 0))
