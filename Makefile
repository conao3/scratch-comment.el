## Makefile

all:

REPO_USER    := conao3
PACKAGE_NAME := scratch-comment
REPO_NAME    := scratch-comment.el

EMACS        ?= emacs
PACKAGE_LINT_DIR ?=
ELS          := $(PACKAGE_NAME).el

GIT_HOOKS    := pre-commit

##################################################

.PHONY: all git-hook help build lint test clean

all: git-hook help

git-hook: $(GIT_HOOKS:%=.git/hooks/%)

.git/hooks/%: git-hooks/%
	cp -a $< $@

help:
	$(info )
	$(info Commands)
	$(info ========)
	$(info   - make          # Install git-hook to your local .git folder)
	$(info   - make build    # Compile Elisp files)
	$(info   - make lint     # Run package-lint and checkdoc)
	$(info   - make test     # Compile Elisp files and test $(PACKAGE_NAME))
	$(info )
	$(info Cleaning)
	$(info ========)
	$(info   - make clean    # Clean compiled files)
	$(info )
	$(info Lint needs Cask or PACKAGE_LINT_DIR; build and test need only Emacs)
	$(info See https://github.com/$(REPO_USER)/$(REPO_NAME)#contribution)
	$(info )

##############################

%.elc: %.el
	$(EMACS) -Q --batch --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile $<

.cask: Cask
	cask install
	touch $@

##############################

build: $(ELS:%.el=%.elc)

define CHECKDOC
(let* ((failed nil)
       (checkdoc-create-error-function
        (lambda (text &rest _) (message "%s" text) (setq failed t) nil)))
  (dolist (file command-line-args-left)
    (checkdoc-file file))
  (kill-emacs (if failed 1 0)))
endef

ifeq ($(strip $(PACKAGE_LINT_DIR)),)
lint: .cask
LINT_EMACS = cask exec $(EMACS) -Q --batch
else
LINT_EMACS = $(EMACS) -Q --batch -L "$(PACKAGE_LINT_DIR)"
endif

lint:
	$(LINT_EMACS) -l package-lint --eval '(setq package-lint-batch-fatal-warnings t)' -f package-lint-batch-and-exit $(ELS)
	$(EMACS) -Q --batch -l checkdoc --eval '$(strip $(CHECKDOC))' $(ELS)

test: build
	$(EMACS) -Q --batch -L . -l $(PACKAGE_NAME)-tests.el -f ert-run-tests-batch-and-exit

clean:
	rm -rf $(ELS:%.el=%.elc) .cask
