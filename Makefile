.PHONY: all babel publish htaccess push assets clean serve serve-apache check-slugs always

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
            la-regle-d-or-confrontee-aux-donnees \
            vitesses-de-convergence-propres-a-chaque-pays \
            vitesses-de-convergence-en-panel
NOTES_EN := properties-of-the-ces-production-function ma-representation-of-an-ar2-process \
            plotting-a-gdp-time-series mankiw-romer-weil-1992-data simulating-the-solow-model \
            the-solow-model the-solow-model-in-discrete-time first-order-differential-equations \
            systems-of-linear-differential-equations \
            ols-bias-in-an-ar1-process \
            the-kalman-filter \
            the-golden-rule-and-the-data \
            country-specific-convergence-speeds \
            convergence-speeds-in-a-panel

# Notes with Python blocks, executed by babel before the export.
CODE_FR := $(filter-out representation-ma-du-processus-ar2 fonction-de-production-ces,$(NOTES_FR))
CODE_EN := $(filter-out ma-representation-of-an-ar2-process properties-of-the-ces-production-function,$(NOTES_EN))

# Incremental build. Its state lives in .build/ (ignored by git): the
# org-publish cache (see publish.el) and one stamp per note whose blocks have
# been executed. Babel reruns a note only when its index.org is newer than its
# stamp, and org-publish exports only the files newer than its cache; the
# export itself executes no block (:eval no-export, see publish.el). Every
# page depends on publish.el, so the export is forced when publish.el is newer
# than the last publication, or when output/index.html is missing. FORCE=1
# (on the make command line, or in the environment of ithaca-ci.sh) redoes
# everything. Never remove output/ without .build/.
BABEL_STAMPS := $(patsubst %,.build/babel/blog/%.stamp,$(CODE_FR)) \
                $(patsubst %,.build/babel/blog-en/%.stamp,$(CODE_EN))
PUBLISH_STAMP := .build/publish.stamp
REPUBLISH := $(or $(FORCE),$(shell [ $(PUBLISH_STAMP) -nt publish.el ] && [ -f output/index.html ] || echo 1))

ifneq ($(FORCE),)
$(BABEL_STAMPS): always
endif

babel: $(BABEL_STAMPS)

.build/babel/%.stamp: %/index.org
	./org-babel.sh $<
	@mkdir -p $(@D) && touch $@

# The notes indexes (pages/posts/index.org, pages/en/posts/index.org) are
# written by notes-index.sh from the note directories; they are not versioned.
publish: babel
	@./notes-index.sh
	@echo "org-publish: $(if $(REPUBLISH),every file (forced),files changed since the last publication)"
	@$(EMACS) --batch --no-init --load publish.el --eval "(org-publish-all $(if $(REPUBLISH),t))"
	@mkdir -p .build && touch $(PUBLISH_STAMP)

always:

# Language redirection rules, generated from publish.el into output/posts/ and
# output/en/posts/ (dotfiles are deployed by the rsync of `make push` and of
# ithaca-ci.sh).
htaccess:
	@$(EMACS) --batch --no-init --load publish.el --funcall sa/write-htaccess

assets: htaccess
	@rsync --recursive -avz assets/fonts output
	@rsync --recursive -avz assets/fontawesome output
	@rsync --recursive -avz assets/css output
	@rsync --recursive -avz assets/highlight output
	@rsync --recursive -avz assets/mathjax output
	@rsync --recursive -avz assets/js output
	@rsync --recursive -avz assets/images output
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
