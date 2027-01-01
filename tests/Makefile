################################################################################
##
## RAGE1 test suite entry points (doc/testing/TEST-PLAN.md §3.3)
## Included from the top Makefile; run from the repository root.
##
## A tier whose runner does not exist yet reports NOT IMPLEMENTED and fails:
## a missing tier is never a silent pass.
##
################################################################################

# JNEXT version the suite runs with, the installed jnext (§3.4, #316); jnext.sh warns on a mismatch
JNEXT_VERSION		= 1.5.52
export JNEXT_VERSION

TESTS_DIR		= tests
TEST_RESULTS_DIR	= $(TESTS_DIR)/results
FULL			?= 0
ONLY			?=
CPC_TAPE		?= 0
CPC_PLATFORM		?=
CPC_MEDIA		?=

.PHONY: test test-full test-build test-tools test-units test-cpc-units test-integration test-cpc test-perf test-soak test-coverage test-update-refs

# tiers B (native targets) + T + U (primary targets, ZX and CPC) + I + C; every tier runs even if one fails
test:
	failed=""; \
	for t in test-build test-tools test-units test-cpc-units test-integration test-cpc; do \
		echo "===== make $$t"; \
		$(MYMAKE) $$t FULL=$(FULL) ONLY=$(ONLY) || failed="$$failed $$t"; \
	done; \
	if [ -n "$$failed" ]; then echo "===== make test: FAILED:$$failed"; exit 1; fi; \
	echo "===== make test: all tiers passed"

# make test with FULL=1 everywhere, plus tier P (the nightly job); the runs
# record coverage (JNEXT_COVERAGE=1) and tier P the profile (PROFILE=1) for
# the P-03 and P-04 reports; the P-05 soak runs last, without coverage
test-full:
	failed=""; \
	$(MYMAKE) test FULL=1 ONLY=$(ONLY) JNEXT_COVERAGE=1 || failed="$$failed test"; \
	echo "===== make test-perf"; \
	$(MYMAKE) test-perf PROFILE=1 || failed="$$failed test-perf"; \
	echo "===== make test-coverage"; \
	$(MYMAKE) test-coverage || failed="$$failed test-coverage"; \
	echo "===== make test-soak"; \
	$(MYMAKE) test-soak JNEXT_COVERAGE=0 || failed="$$failed test-soak"; \
	if [ -n "$$failed" ]; then echo "===== make test-full: FAILED:$$failed"; exit 1; fi; \
	echo "===== make test-full: all tiers passed"

# tier B: build tests (FULL=1 adds the forced-target builds)
test-build:
	if [ -x $(TESTS_DIR)/build/run.sh ]; then \
		FULL=$(FULL) $(TESTS_DIR)/build/run.sh; \
	else \
		echo "NOT IMPLEMENTED: tier B ($(TESTS_DIR)/build/run.sh does not exist yet)"; exit 1; \
	fi

# tier T: tool tests; a passing TODO test (XPASS) fails the run
test-tools:
	mkdir -p $(TEST_RESULTS_DIR)
	status=0; prove -r $(TESTS_DIR)/tools $(TESTS_DIR)/datagen >$(TEST_RESULTS_DIR)/tools.log 2>&1 || status=$$?; \
	cat $(TEST_RESULTS_DIR)/tools.log; \
	if grep -q 'TODO passed' $(TEST_RESULTS_DIR)/tools.log; then \
		echo "XPASS: a TODO test passed: remove its TODO marker"; status=1; \
	fi; \
	exit $$status

# tier U: subsystem test programs (ONLY=prog,... FULL=1)
test-units:
	if [ -x $(TESTS_DIR)/lib/run-units.sh ]; then \
		FULL=$(FULL) ONLY=$(ONLY) $(TESTS_DIR)/lib/run-units.sh; \
	else \
		echo "NOT IMPLEMENTED: tier U ($(TESTS_DIR)/lib/run-units.sh does not exist yet)"; exit 1; \
	fi

# tier U on the CPC: programs under z88dk-ticks (ONLY=prog,... FULL=1)
test-cpc-units:
	FULL=$(FULL) ONLY=$(ONLY) $(TESTS_DIR)/lib/run-cpc-units.sh

# tier I: integration tests (ONLY=...)
test-integration:
	if [ -x $(TESTS_DIR)/lib/run-integration.sh ]; then \
		ONLY=$(ONLY) $(TESTS_DIR)/lib/run-integration.sh; \
	else \
		echo "NOT IMPLEMENTED: tier I ($(TESTS_DIR)/lib/run-integration.sh does not exist yet)"; exit 1; \
	fi

# tier C: CPC games in Caprice32 (ONLY=C-...; CPC_TAPE=1 also runs the tape
# scenarios, #437; CPC_PLATFORM=cpc464|cpc6128 and CPC_MEDIA=disc|tape select
# a share of them, #445); needs Caprice32 (CAP32DIR) and Xvfb
test-cpc:
	ONLY=$(ONLY) CPC_TAPE=$(CPC_TAPE) CPC_PLATFORM=$(CPC_PLATFORM) CPC_MEDIA=$(CPC_MEDIA) $(TESTS_DIR)/cpc/run.sh

# tier P: performance (P-01, P-02, P-06) on every game (ONLY=game,...); with
# PROFILE=1 also the P-03 per-function profile (tests/results/perf/profile.txt)
test-perf:
	ONLY=$(ONLY) $(TESTS_DIR)/perf/run.sh

# tier P: P-05 random-input soak on every game of games/ (ONLY=game,...)
test-soak:
	ONLY=$(ONLY) $(TESTS_DIR)/soak/run.sh

# tier P, P-04 report: engine functions with no executed block over the tier U
# and tier I runs made with JNEXT_COVERAGE=1 (tests/results/coverage/report.txt)
test-coverage:
	perl $(TESTS_DIR)/perf/coverage.pl --results $(TEST_RESULTS_DIR)

# regenerate the reference files of the named tests (ONLY= required); review before committing
# a tier T test (tests/tools/<ID>.t) is run with UPDATE_REFS=1; U-* names go to the tier U
# runner, UC-* names to the CPC tier U runner, I-* names to the tier I runner, C-* names to the
# tier C runner; any other name is an error
test-update-refs:
	if [ -z "$(ONLY)" ]; then echo "ERROR: make test-update-refs needs ONLY=<test>[,<test>...]"; exit 1; fi
	failed=""; units=""; cunits=""; integ=""; cpc=""; \
	for t in $$(echo "$(ONLY)" | tr ',' ' '); do \
		if [ -f $(TESTS_DIR)/tools/$$t.t ]; then \
			UPDATE_REFS=1 perl $(TESTS_DIR)/tools/$$t.t || failed="$$failed $$t"; \
		else case "$$t" in \
			U-*) units="$$units,$$t" ;; \
			UC-*) cunits="$$cunits,$$t" ;; \
			I-*) integ="$$integ,$$t" ;; \
			C-*) cpc="$$cpc,$$t" ;; \
			*)   echo "ERROR: $$t is not a tier T, U, UC, I or C test name"; failed="$$failed $$t" ;; \
		esac; fi; \
	done; \
	for r in lib/run-units.sh:$${units#,} lib/run-cpc-units.sh:$${cunits#,} lib/run-integration.sh:$${integ#,} cpc/run.sh:$${cpc#,}; do \
		names="$${r#*:}"; r="$${r%%:*}"; \
		[ -n "$$names" ] || continue; \
		if [ -x $(TESTS_DIR)/$$r ]; then \
			UPDATE_REFS=1 ONLY=$$names $(TESTS_DIR)/$$r || failed="$$failed $$r"; \
		else \
			echo "NOT IMPLEMENTED: $(TESTS_DIR)/$$r does not exist yet"; failed="$$failed $$r"; \
		fi; \
	done; \
	if [ -n "$$failed" ]; then echo "make test-update-refs: FAILED:$$failed"; exit 1; fi
