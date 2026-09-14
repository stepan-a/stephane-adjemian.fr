.PHONY: all babel publish htaccess push assets clean serve serve-apache check-slugs

all: publish assets clean

OS := $(shell uname -s)
ARCH := $(shell uname -p)

ifeq ($(OS), Linux)
	EMACS=/usr/bin/emacs
endif
ifeq ($(OS),Darwin)
	ifeq ($(ARCH), arm)
		EMACS=/opt/homebrew/bin/emacs
	else
	    EMACS=/usr/local/opt/emacs
	endif
endif

# Notes (directory names). The French -> English map lives in publish.el
# (sa/blog-slugs); `make check-slugs` checks that these lists agree with it.
NOTES_FR := representation-ma-du-processus-ar2 \
            simulation-du-modele-de-solow \
            modele-de-solow \
            representer-graphiquement-une-serie-temporelle-du-pib \
            fonction-de-production-ces \
            donnees-mankiw-romer-weil-1992 \
            modele-de-solow-en-temps-discret \
            equations-differentielles-du-premier-ordre \
            systemes-d-equations-differentielles-lineaires \
            biais-de-l-estimateur-mco-d-un-processus-ar1 \
            filtre-de-kalman \
            la-regle-d-or-confrontee-aux-donnees
NOTES_EN := properties-of-the-ces-production-function ma-representation-of-an-ar2-process \
            plotting-a-gdp-time-series mankiw-romer-weil-1992-data simulating-the-solow-model \
            the-solow-model the-solow-model-in-discrete-time first-order-differential-equations \
            systems-of-linear-differential-equations \
            ols-bias-in-an-ar1-process \
            the-kalman-filter \
            the-golden-rule-and-the-data

# Notes with Python blocks: babel execution before export, and rewriting of the
# exported <pre> blocks so that highlight.js colours them.
CODE_FR := $(filter-out representation-ma-du-processus-ar2 fonction-de-production-ces,$(NOTES_FR))
CODE_EN := $(filter-out ma-representation-of-an-ar2-process properties-of-the-ces-production-function,$(NOTES_EN))
HTML_CODE := $(patsubst %,output/posts/%/index.html,$(CODE_FR)) \
             $(patsubst %,output/en/posts/%/index.html,$(CODE_EN))

babel:
	@for n in $(CODE_FR); do ./org-babel.sh blog/$$n/index.org || exit 1; done
	@for n in $(CODE_EN); do ./org-babel.sh blog-en/$$n/index.org || exit 1; done

publish: babel
	@$(EMACS) --batch --no-init --load publish.el --funcall org-publish-all
	@for f in $(HTML_CODE); do \
	  sed -i 's/<pre class="src src-python">/<pre><code class="language-python">/g; s/<\/pre>/<\/code><\/pre>/g' $$f; \
	done

# Language redirection rules, generated from publish.el into output/posts/ and
# output/en/posts/ (dotfiles inside subdirectories are deployed by both rsync
# and the CI's scp -r output/*; a top-level output/.htaccess would not be).
htaccess:
	@$(EMACS) --batch --no-init --load publish.el --funcall sa/write-htaccess

assets: htaccess
	@rsync --recursive -avz assets/fonts output
	@rsync --recursive -avz assets/fontawesome output
	@rsync --recursive -avz assets/css output
	@rsync --recursive -avz assets/highlight output
	@rsync --recursive -avz assets/dynare output
	@rsync --recursive -avz assets/papers output
	@rsync --recursive -avz assets/thesis output
	@rsync --recursive -avz assets/oldies output
	@rsync assets/stepan.gpg-pub.asc output
	@rsync assets/favicon.ico output

clean:
	@rm -rf output/posts/.ltx output/en/posts/.ltx
	@for n in $(NOTES_FR); do rm -rf output/posts/$$n/.ltx; done
	@for n in $(NOTES_EN); do rm -rf output/en/posts/$$n/.ltx; done

push: publish assets clean
	@rsync --recursive -avz --progress output/* puck:/puck/www/stephane-adjemian.fr

# python's http.server ignores .htaccess: no language redirection with `serve`.
serve: publish assets clean
	@cd output; python3 -m http.server

# User-mode Apache on 127.0.0.1:8080 honouring the .htaccess files (Ctrl-C to stop).
serve-apache:
	@mkdir -p /tmp/sa-httpd
	/usr/sbin/apache2 -f $(CURDIR)/tools/httpd-local.conf -DFOREGROUND \
	  -C "Define DOCROOT $(CURDIR)/output" -C "Define RUNDIR /tmp/sa-httpd"

check-slugs:
	@for n in $(NOTES_FR); do \
	  test -f blog/$$n/index.org || echo "missing blog/$$n/index.org"; \
	  grep -q "(\"$$n\" \\." publish.el || echo "$$n absent from sa/blog-slugs"; done
	@for n in $(NOTES_EN); do \
	  test -f blog-en/$$n/index.org || echo "missing blog-en/$$n/index.org"; \
	  grep -q "\"$$n\")" publish.el || echo "$$n absent from sa/blog-slugs"; done
	@for d in blog-en/*/; do n=$$(basename $$d); \
	  echo " $(NOTES_EN) " | grep -q " $$n " || echo "$$n translated but absent from NOTES_EN"; done 2>/dev/null; true
	@echo "check-slugs done"
