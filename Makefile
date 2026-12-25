.PHONY: all babel publish htaccess push assets clean serve serve-apache always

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

# Notes: the directories of blog/ (French) and blog-en/ (English) holding an
# index.org. The French -> English correspondence is read by publish.el from
# the #+ORIGINAL keyword of the English notes.
NOTES_FR := $(patsubst blog/%/index.org,%,$(wildcard blog/*/index.org))
NOTES_EN := $(patsubst blog-en/%/index.org,%,$(wildcard blog-en/*/index.org))

# Notes with Python or shell blocks, executed by babel before the export.
CODE_RE := ^[[:space:]]*\#\+begin_src[[:space:]]+(python|bash|sh)([[:space:]]|$$)
CODE_FR := $(patsubst blog/%/index.org,%,$(shell grep -liE '$(CODE_RE)' $(wildcard blog/*/index.org) /dev/null))
CODE_EN := $(patsubst blog-en/%/index.org,%,$(shell grep -liE '$(CODE_RE)' $(wildcard blog-en/*/index.org) /dev/null))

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
	@rsync --recursive -avz assets/pyodide output
	@rsync --recursive -avz assets/js output
# Submodule shared with the application https://dynare.adjemian.eu/prior/: only
# the files used by the notes.
	@mkdir -p output/priors
	@rsync -avz $(addprefix assets/priors/web/,priors.css priors.js priors.json priors.py prior_specification.m) output/priors
	@rsync --recursive -avz assets/images output
	@rsync --recursive -avz assets/dynare output
	@rsync --recursive -avz assets/papers output
	@rsync --recursive -avz assets/thesis output
	@rsync --recursive -avz assets/oldies output
	@rsync assets/stepan.gpg-pub.asc output
	@rsync assets/favicon.ico output
	@rsync assets/.htaccess output

clean:
	@rm -rf output/posts/.ltx output/en/posts/.ltx
	@for n in $(NOTES_FR); do rm -rf output/posts/$$n/.ltx; done
	@for n in $(NOTES_EN); do rm -rf output/en/posts/$$n/.ltx; done

push: publish assets clean
	@rsync --recursive -avz --progress output/* output/.htaccess puck:/puck/www/stephane-adjemian.fr

# python's http.server ignores .htaccess: no language redirection with `serve`.
serve: publish assets clean
	@cd output; python3 -m http.server

# User-mode Apache on 127.0.0.1:8080 honouring the .htaccess files (Ctrl-C to stop).
serve-apache:
	@mkdir -p /tmp/sa-httpd
	/usr/sbin/apache2 -f $(CURDIR)/tools/httpd-local.conf -DFOREGROUND \
	  -C "Define DOCROOT $(CURDIR)/output" -C "Define RUNDIR /tmp/sa-httpd"
