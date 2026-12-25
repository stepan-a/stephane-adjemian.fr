(setq user-full-name "Stephane Adjemian")
(setq user-mail-address "stepan@adjemian.eu")
(set-language-environment "UTF-8")

(require 'package)
(setq package-enable-at-startup nil)
(add-to-list 'package-archives '("melpa" . "http://melpa.org/packages/"))
(package-initialize)



;;; Bilingual blog (French notes under blog/, British-English notes under blog-en/).
;;;
;;; A note is a directory of blog/ or blog-en/ holding an index.org.  An
;;; English note that translates a French one says so in its header,
;;; "#+ORIGINAL: <French directory>"; `sa/blog-slugs', the French -> English
;;; map, is read from these keywords.  It drives the language-switch link in
;;; the preamble, the canonical and hreflang links in <head>, and the two
;;; generated .htaccess files (`sa/write-htaccess').

(defconst sa/root (file-name-directory (or load-file-name buffer-file-name default-directory))
  "Root directory of the site sources.")

;; The org-publish cache belongs to the build state in .build/ (see the
;; Makefile): it must disappear together with output/, never alone.
(setq org-publish-timestamp-directory (expand-file-name ".build/org-timestamps/" sa/root))

(defconst sa/site-url "https://stephane-adjemian.fr")
;; MathJax is served from the site (assets/mathjax/, deployed by `make
;; assets`): no request to a third-party CDN.
(require 'ox-html)
(setf (alist-get 'path org-html-mathjax-options) '("/mathjax/tex-mml-chtml.js"))

(defun sa/blog-dir-notes (dir)
  "Directory names of the notes in DIR (blog or blog-en), sorted."
  (let ((root (expand-file-name dir sa/root)))
    (sort (seq-filter (lambda (n) (file-exists-p (expand-file-name (concat n "/index.org") root)))
                      (and (file-directory-p root)
                           (directory-files root nil "\\`[^.]")))
          #'string<)))

(defun sa/org-keyword (file keyword)
  "Value of the first #+KEYWORD: line of FILE, or nil."
  (with-temp-buffer
    (insert-file-contents file)
    (let ((case-fold-search t))
      (when (re-search-forward (format "^#\\+%s:[ \t]*\\(.*?\\)[ \t]*$" keyword) nil t)
        (let ((v (match-string 1))) (and (not (string-empty-p v)) v))))))

(defconst sa/blog-slugs
  (mapcan (lambda (en)
            (let ((fr (sa/org-keyword (expand-file-name (format "blog-en/%s/index.org" en) sa/root)
                                      "ORIGINAL")))
              (when fr
                (unless (member fr (sa/blog-dir-notes "blog"))
                  (error "blog-en/%s: #+ORIGINAL %s is not a note of blog/" en fr))
                (list (cons fr en)))))
          (sa/blog-dir-notes "blog-en"))
  "French slug -> English slug of the translated notes, from the #+ORIGINAL keywords.")

(defun sa/blog-translated-p (slug-en)
  "Non-nil if the English note SLUG-EN exists in blog-en/."
  (and slug-en
       (file-exists-p (expand-file-name (format "blog-en/%s/index.org" slug-en) sa/root))))

(defun sa/blog-note (info)
  "Return (LANG SLUG-FR SLUG-EN) for the note being exported, nil for pages.
SLUG-EN (or SLUG-FR) is nil for a note without translation (or original)."
  (let* ((file (plist-get info :input-file))
         (dir (and file (directory-file-name (file-name-directory file))))
         (slug (and dir (file-name-nondirectory dir)))
         (parent (and dir (file-name-nondirectory (directory-file-name (file-name-directory dir))))))
    (cond ((and (equal parent "blog") (equal (file-name-nondirectory file) "index.org"))
           (list "fr" slug (cdr (assoc slug sa/blog-slugs))))
          ((and (equal parent "blog-en") (equal (file-name-nondirectory file) "index.org"))
           (list "en" (car (rassoc slug sa/blog-slugs)) slug)))))

(defun sa/page-place (info)
  "Return (LANG SECTION) for the page or note being exported.
LANG is \"fr\" or \"en\", SECTION one of teaching, research, notes or nil (home)."
  (let* ((file (plist-get info :input-file))
         (rel (if file (file-relative-name file sa/root) "")))
    (cond ((string-prefix-p "blog-en/" rel) '("en" notes))
          ((string-prefix-p "blog/" rel) '("fr" notes))
          ((string-prefix-p "pages/en/posts/" rel) '("en" notes))
          ((string-prefix-p "pages/posts/" rel) '("fr" notes))
          ((string-prefix-p "pages/teaching/" rel) '("fr" teaching))
          ((string-prefix-p "pages/research/" rel) '("fr" research))
          (t '("fr" nil)))))

(defun sa/page-switch (info)
  "Href, language and label of the link to the other edition, or nil."
  (let ((rel (file-relative-name (plist-get info :input-file) sa/root)))
    (pcase (sa/blog-note info)
      (`("fr" ,_ ,en)
       (and (sa/blog-translated-p en)
            (list (format "/en/posts/%s/?lang=en" en) "en" "English")))
      (`("en" ,fr ,_)
       (and fr (list (format "/posts/%s/?lang=fr" fr) "fr" "Français")))
      (_ (cond ((equal rel "pages/posts/index.org") '("/en/posts/?lang=en" "en" "English"))
               ((equal rel "pages/en/posts/index.org") '("/posts/?lang=fr" "fr" "Français")))))))

(defun sa/site-header (info)
  "Header shared by every page: the name, the sections and the language switch."
  (pcase-let* ((`(,lang ,section) (sa/page-place info))
               (switch (sa/page-switch info))
               (labels (if (equal lang "en")
                           '((teaching "/teaching/" "Teaching")
                             (research "/research/" "Research")
                             (notes "/en/posts/" "Notes"))
                         '((teaching "/teaching/" "Enseignement")
                           (research "/research/" "Recherche")
                           (notes "/posts/" "Notes")))))
    (concat
     "<header class=\"site-header\">\n<div class=\"site-header-inner\">\n"
     "<a class=\"site-name\" href=\"/\">Stéphane Adjemian</a>\n"
     (format "<nav aria-label=\"%s\">\n" (if (equal lang "en") "Main navigation" "Navigation principale"))
     (mapconcat (lambda (l)
                  (format "<a href=\"%s\"%s>%s</a>\n" (nth 1 l)
                          (if (eq (car l) section) " aria-current=\"page\"" "")
                          (nth 2 l)))
                labels "")
     (if switch
         (format "<a class=\"site-lang\" href=\"%s\" lang=\"%s\" hreflang=\"%s\">%s</a>\n"
                 (nth 0 switch) (nth 1 switch) (nth 1 switch) (nth 2 switch))
       "")
     "</nav>\n</div>\n</header>\n")))

(defun sa/blog-preamble (info)
  "Site header, then the title of the note and its metadata line."
  (let* ((spec (org-html-format-spec info))
         (en (equal (car (sa/blog-note info)) "en")))
    (concat
     (sa/site-header info)
     "<div class=\"note-head\">\n"
     (format-spec "<h1 class=\"title\">%t</h1>\n" spec)
     (format-spec "<p class=\"note-meta\">%d" spec)
     (format " · <a href=\"./index.org\">%s</a>" (if en "Org source" "Source org"))
     "</p>\n</div>\n")))

(defun sa/blog-head-alternates (output _backend info)
  "Final-output filter: canonical link and, when both editions exist, hreflang alternates."
  (pcase (sa/blog-note info)
    (`(,lang ,fr ,en)
     (let* ((url-fr (format "%s/posts/%s/" sa/site-url fr))
            (url-en (format "%s/en/posts/%s/" sa/site-url en))
            (canonical (if (equal lang "fr") url-fr url-en))
            (links (concat
                    (format "<link rel=\"canonical\" href=\"%s\" />\n" canonical)
                    (when (and fr (sa/blog-translated-p en))
                      (format "<link rel=\"alternate\" hreflang=\"fr\" href=\"%s\" />\n<link rel=\"alternate\" hreflang=\"en\" href=\"%s\" />\n<link rel=\"alternate\" hreflang=\"x-default\" href=\"%s\" />\n"
                              url-fr url-en url-en)))))
       (replace-regexp-in-string "</head>" (concat links "</head>") output t t)))
    (_ output)))

(defun sa/blog-wide-math (output _backend info)
  "Final-output filter: load the script that lets too wide inline formulas scroll."
  (if (sa/blog-note info)
      (replace-regexp-in-string
       "</head>" "<script src=\"/js/formules-larges.js\" defer></script>\n</head>" output t t)
    output))

(defconst sa/css-version "3"
  "Version appended to the stylesheet addresses (style.css?v=N).
Increase it when a stylesheet change must reach the visitors who still hold
the old file in their cache: a new address is fetched again.  Keep it in step
with the @import of base.css in stylesheet.css and stylesheet-blog.css, and
with the draft lists written by ithaca-ci.sh.")

(defun sa/html-css-version (output _backend _info)
  "Final-output filter: append ?v=`sa/css-version' to the stylesheet links."
  (replace-regexp-in-string
   "\\(href=\"\\(?:[^\"?]*/\\)?css/[A-Za-z0-9_-]+\\.css\\)\""
   (concat "\\1?v=" sa/css-version "\"") output t))

(defun sa/html-table-wrap (text backend _info)
  "Table filter: put each table in a div.tableau, which scrolls horizontally
when the table is wider than the screen (see base.css).  Scrolling the table
itself would need display: block, which loses its table layout."
  (if (org-export-derived-backend-p backend 'html)
      (concat "<div class=\"tableau\">\n" text "</div>\n")
    text))

(defun sa/blog-copy-code (output _backend info)
  "Final-output filter: a button copying each code block to the clipboard.
The markup is added client side, to the <pre> elements that hold a <code>,
which are exactly the source blocks rewritten by `sa/html-src-code'."
  (pcase (sa/blog-note info)
    (`(,lang ,_ ,_)
     (let* ((copier (if (equal lang "fr") "copier" "copy"))
            (copie (if (equal lang "fr") "copié" "copied"))
            (script
             (format "<script>
document.addEventListener('DOMContentLoaded', function () {
  document.querySelectorAll('pre > code').forEach(function (code) {
    var pre = code.parentNode, box = document.createElement('div');
    box.className = 'copie-boite';
    pre.parentNode.insertBefore(box, pre);
    box.appendChild(pre);
    var bouton = document.createElement('button');
    bouton.type = 'button';
    bouton.className = 'copie-bouton';
    bouton.textContent = '%s';
    bouton.addEventListener('click', function () {
      var fini = function () {
        bouton.textContent = '%s';
        bouton.classList.add('fait');
        setTimeout(function () {
          bouton.textContent = '%s';
          bouton.classList.remove('fait');
        }, 1500);
      };
      if (navigator.clipboard && window.isSecureContext) {
        navigator.clipboard.writeText(code.innerText).then(fini);
      } else {
        var zone = document.createElement('textarea');
        zone.value = code.innerText;
        zone.setAttribute('readonly', '');
        zone.style.position = 'fixed';
        zone.style.left = '-9999px';
        document.body.appendChild(zone);
        zone.select();
        try { document.execCommand('copy'); fini(); } catch (e) { }
        document.body.removeChild(zone);
      }
    });
    box.appendChild(bouton);
  });
});
</script>\n" copier copie copier)))
       (replace-regexp-in-string "</body>" (concat script "</body>") output t t)))
    (_ output)))

(defun sa/html-src-code (text _backend _info)
  "Src-block filter: Python, MATLAB and Dynare blocks as <pre><code class=\"language-…\">.
This is the markup that highlight.js colours; the code itself is escaped, so
the only </pre> in TEXT closes the block."
  (when (string-match "<pre class=\"src src-\\(python\\|matlab\\|dynare\\)\">" text)
    (let ((lang (match-string 1 text)))
      (string-replace "</pre>" "</code></pre>"
                      (replace-match (format "<pre><code class=\"language-%s\">" lang)
                                     t t text)))))

(defun sa/html-dynare-grammar (output _backend _info)
  "Final-output filter: load the Dynare grammar in the pages that need it.
highlight.js has none; ours is highlight/languages/dynare.js, loaded right
after highlight.js, from the same directory."
  (if (and (string-search "class=\"language-dynare\"" output)
           (string-match "<script src=\"\\([^\"]*highlight/\\)highlight\\.min\\.js\"></script>" output))
      (replace-match (concat (match-string 0 output) "\n<script src=\""
                             (match-string 1 output) "languages/dynare.js\"></script>")
                     t t output)
    output))

(defun sa/htaccess-text (from to rules)
  "Text of the .htaccess for the FROM language directory redirecting to TO."
  (let ((prefix (if (equal from "fr") "/posts/" "/en/posts/"))
        (other (if (equal from "fr") "en" "fr")))
    (concat
     (format "# Generated by sa/write-htaccess in publish.el (make htaccess); do not edit.
# Default language from Accept-Language on first visit, explicit choice (?lang=xx)
# remembered in a cookie which then wins; crawlers are never redirected.
RewriteEngine On

# 1. Explicit choice from the language switch: set the cookie and drop the query.
RewriteCond %%{QUERY_STRING} (^|&)lang=fr(&|$)
RewriteRule ^(.*)$ %s$1 [E=SETLANG:fr,QSD,R=302,L]
RewriteCond %%{QUERY_STRING} (^|&)lang=en(&|$)
RewriteRule ^(.*)$ %s$1 [E=SETLANG:en,QSD,R=302,L]
Header always set Set-Cookie \"lang=%%{SETLANG}e; Path=/; Max-Age=31536000; SameSite=Lax\" env=SETLANG

# 2. Crawlers: no redirection, they get canonical and hreflang links instead.
RewriteCond %%{HTTP_USER_AGENT} (bot|crawl|spider|slurp|archiver|facebookexternalhit|preview) [NC]
RewriteRule ^ - [L]

# 3. Wanted language: the cookie first, otherwise the first Accept-Language tag.
RewriteCond %%{HTTP_COOKIE} (^|;\\s*)lang=%s(;|$)
RewriteRule ^ - [E=WANT:%s]
RewriteCond %%{HTTP_COOKIE} !(^|;\\s*)lang=(fr|en)(;|$)
RewriteCond %%{HTTP:Accept-Language} ^.+$
RewriteCond %%{HTTP:Accept-Language} %s^\\s*fr [NC]
RewriteRule ^ - [E=WANT:%s]

# 4. Redirect to the other edition (302, never 301), notes with a twin only.
" prefix prefix other other (if (equal from "fr") "!" "") other)
     (mapconcat (lambda (rule)
                  (format "RewriteCond %%{ENV:WANT} =%s\nRewriteRule %s [R=302,L]\n" other rule))
                rules "")
     "
# 5. Caches must key on both inputs of the decision.
Header always merge Vary Cookie
Header always merge Vary Accept-Language
")))

(defun sa/write-htaccess ()
  "Write output/posts/.htaccess and output/en/posts/.htaccess from `sa/blog-slugs'."
  (let* ((pairs (seq-filter (lambda (p) (sa/blog-translated-p (cdr p))) sa/blog-slugs))
         (index-fr (and pairs (list "^(index\\.html)?$ /en/posts/")))
         (index-en (and pairs (list "^(index\\.html)?$ /posts/")))
         (rules-fr (append index-fr
                           (mapcar (lambda (p) (format "^%s(/|/index\\.html)?$ /en/posts/%s/" (car p) (cdr p))) pairs)))
         (rules-en (append index-en
                           (mapcar (lambda (p) (format "^%s(/|/index\\.html)?$ /posts/%s/" (cdr p) (car p))) pairs))))
    (dolist (spec `(("output/posts/.htaccess" "fr" "en" ,rules-fr)
                    ("output/en/posts/.htaccess" "en" "fr" ,rules-en)))
      (let ((file (expand-file-name (nth 0 spec) sa/root)))
        (make-directory (file-name-directory file) t)
        (with-temp-file file
          (insert (sa/htaccess-text (nth 1 spec) (nth 2 spec) (nth 3 spec))))
        (message "Wrote %s (%d redirect rules)" file (length (nth 3 spec)))))))

(defun sa/site-footer (info)
  "Footer shared by every page: licence and sources."
  (let ((en (equal (car (sa/page-place info)) "en")))
    (concat
     "<footer class=\"site-footer\">\n<div class=\"site-footer-inner\">\n"
     (format "<span>%s <a rel=\"license\" href=\"https://creativecommons.org/share-your-work/public-domain/cc0/\">CC0</a></span>\n"
             (if en "Texts under the" "Textes sous licence"))
     (format "<span>%s <a href=\"https://www.gnu.org/software/emacs/\">Emacs</a> %s <a href=\"https://orgmode.org\">Org</a> · <a href=\"https://github.com/stepan-a/stephane-adjemian.fr\">%s</a></span>\n"
             (if en "Made with" "Fait avec") (if en "and" "et")
             (if en "Sources on GitHub" "Sources sur GitHub"))
     "</div>\n</footer>\n")))

(use-package ox-publish
  :init
  (setq  org-html-validation-link nil
         make-backup-files nil
         org-src-fontify-natively nil
         org-confirm-babel-evaluate nil
         org-src-tab-acts-natively t
         org-html-htmlize-output-type nil)
  :config
  (org-add-link-type
   "color"
   (lambda (path)
     (message (concat "color "
                      (progn (add-text-properties
                              0 (length path)
                              (list 'face `((t (:foreground ,path))))
                              path) path))))
   (lambda (path desc format)
     (cond
      ((eq format 'html)
       (format "<span style=\"color:%s;\">%s</span>" path desc))
      ((eq format 'latex)
       (format "{\\color{%s}%s}" path desc)))))

  (org-babel-do-load-languages
   'org-babel-load-languages
   '(
     (emacs-lisp . t)
     (org . t)
     (shell . t)
     (python . t)
     (gnuplot . t)
     (matlab . t)
     (R . t)
     ))
  ;; The blocks are executed by org-babel.sh before the export (see the
  ;; Makefile), which leaves figures and results in the sources.  Without this,
  ;; the export would execute again every block that has a :session, whatever
  ;; its :exports, and could only run once the note's venv exists.
  (setq org-babel-default-header-args
        (cons '(:eval . "no-export")
              (assq-delete-all :eval (copy-alist org-babel-default-header-args))))
  (setq org-publish-project-alist
        `(
          ;; Content that should be processed.
          ("pages"
           :base-directory "./pages"
           :base-extension "org"
           :publishing-directory "./output"
           :recursive t
           :publishing-function org-html-publish-to-html
           :headline-levels 4
           :section-numbers nil
           :html-head nil
           :html-head-include-default-style nil
           :html-head-include-scripts nil
           :html-preamble sa/site-header
           :html-postamble sa/site-footer
           :filter-final-output (sa/html-css-version)
           :filter-table (sa/html-table-wrap)
           )
          ("blog"
           :base-directory "./blog"
           :base-extension "org"
           :publishing-directory "./output/posts"
           :recursive t
           :publishing-function org-html-publish-to-html
           :headline-levels 4
           :section-numbers nil
           :html-head nil
           :html-head-include-default-style nil
           :html-head-include-scripts nil
           :html-preamble sa/blog-preamble
           :html-postamble sa/site-footer
           :filter-final-output (sa/blog-head-alternates sa/blog-copy-code sa/blog-wide-math sa/html-dynare-grammar sa/html-css-version)
           :filter-src-block (sa/html-src-code)
           :filter-table (sa/html-table-wrap)
           )
          ;; English edition of the notes: same options, published under /en/posts/.
          ("blog-en"
           :base-directory "./blog-en"
           :base-extension "org"
           :publishing-directory "./output/en/posts"
           :recursive t
           :publishing-function org-html-publish-to-html
           :headline-levels 4
           :section-numbers nil
           :html-head nil
           :html-head-include-default-style nil
           :html-head-include-scripts nil
           :html-preamble sa/blog-preamble
           :html-postamble sa/site-footer
           :filter-final-output (sa/blog-head-alternates sa/blog-copy-code sa/blog-wide-math sa/html-dynare-grammar sa/html-css-version)
           :filter-src-block (sa/html-src-code)
           :filter-table (sa/html-table-wrap)
           )
          ;; For static files (untouched by emacs)
          ("static-pages"
           :base-directory "./pages"
           :base-extension "asc\\|css\\|scss\\|less\\|ttf\\|woff\\|woff2\\|eot\\|yml\\|json\\|js\\|png\\|ttf\\|jpg\\|gif\\|pdf\\|svg\\|tex\\|m\\|py\\|jl"
           :publishing-directory "./output"
           :recursive t
           :publishing-function org-publish-attachment
           )
          ("static-blog"
           :base-directory "./blog"
           :base-extension "org\\|css\\|yml\\|json\\|js\\|png\\|jpg\\|gif\\|pdf\\|svg\\|tex\\|m\\|py\\|jl"
           :publishing-directory "./output/posts"
           :recursive t
           :publishing-function org-publish-attachment
           )
          ("static-blog-en"
           :base-directory "./blog-en"
           :base-extension "org\\|css\\|yml\\|json\\|js\\|png\\|jpg\\|gif\\|pdf\\|svg\\|tex\\|m\\|py\\|jl"
           :publishing-directory "./output/en/posts"
           :recursive t
           :publishing-function org-publish-attachment
           )

          ;; Combine the previous components in a single one
          ("site" :components ("pages" "blog" "blog-en" "static-pages" "static-blog" "static-blog-en"))))
  )
