SCHEMA=aisqltkt
OBJS := $(shell ./getmaketargets.sh)

# Maven for the Java projects (mock server and test harness): the IBM i open source package
# (yum install maven). Override elsewhere, e.g. "make test-build MVN=mvn".
MVN ?= /QOpenSys/pkgs/bin/mvn
MVN_FLAGS ?= -B -q

# On IBM i, "java" is a PASE launcher outside any JDK, so Maven cannot work out JAVA_HOME from it.
# Default to the Java 8 JDK (what "java" runs by default) unless one is set.
ifeq ($(shell uname),OS400)
JAVA_HOME ?= /QOpenSys/QIBM/ProdData/JavaVM/jdk80/64bit
export JAVA_HOME
endif

.PHONY: all clean test test_all test-build admin admin-clean

all: buildts.txt

/qsys.lib/$(SCHEMA).lib:
	-system -s "RUNSQL SQL('CREATE SCHEMA $(SCHEMA)') COMMIT(*NONE)" && echo created schema $(SCHEMA)

buildts.txt: /qsys.lib/$(SCHEMA).lib  $(OBJS)
	date > buildts.txt
	@echo "================================================================="
	@echo "AI-SQL-Toolkit-IBMi core build complete."
	@echo "Optional: Run 'make admin' to build the 5250 green-screen admin tool."
	@echo "================================================================="

# Build the 5250 green-screen administration tool (requires ILE RPG and DDS compilers)
admin: all
	$(MAKE) -C src/admin all TARGET_LIB=$(SCHEMA)

admin-clean:
	$(MAKE) -C src/admin clean TARGET_LIB=$(SCHEMA)

clean:
	rm -rf .build buildts.txt

.build/%.done: %
	./runsql.sh $(SCHEMA) $<

# One SQL script with the whole toolkit, in build order: the source of each item in $(OBJS)
# (.build/<file>.done is the stamp for <file>), each followed by a newline in case it lacks one.
.build/master_install.sql: $(OBJS)
	mkdir -p $(@D)
	: > $@
	for f in $(patsubst .build/%.done,%,$(OBJS)); do cat "$$f" >> $@; echo >> $@; done

# Build the mock server and the test harness jars. "clean" so that a deployment that preserved old
# file times (e.g. copied with tar) can never leave stale classes behind.
test-build:
	cd mock && $(MVN) $(MVN_FLAGS) clean package
	cd test-harness && $(MVN) $(MVN_FLAGS) clean package

# Options for the test harness. By default the tests for open toolkit bugs (tag known-issue) are
# skipped, so a passing run means no regressions; "make test_all" runs them too.
HARNESS_ARGS ?= --skip known-issue
export HARNESS_ARGS

# Build the toolkit and the test tools, start the mock server, and run the test suite against
# the toolkit through mapepire-server (localhost:8076 by default). See test-harness/README.md.
test: all test-build
	sh test-harness/run-tests.sh

# Like "test", but with the tests for open toolkit bugs (tag known-issue) included, so expect those
# to fail until the bugs are fixed. HARNESS_ARGS on the command line still takes precedence.
test_all: HARNESS_ARGS =
test_all: test
