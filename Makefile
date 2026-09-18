CC      ?= cc
PREFIX  ?= /usr/local
CFLAGS  := -std=c11 -Wall -Wextra -Werror -O2 -Isrc_c
LDFLAGS ?=
BUILD   := build
TARGET  := $(BUILD)/neoc
SEED_C  := bootstrap/neoc_seed.c
SEED_BIN := $(BUILD)/neoc_seed
C_TARGET := $(BUILD)/neoc_c

NC_SRCS := $(shell [ -d src ] && find src -type f -name '*.nc' | sort)
C_SRCS  := $(shell [ -d src_c ] && find src_c -type f -name '*.c' | sort)
C_OBJS  := $(patsubst src_c/%.c,$(BUILD)/obj_c/%.o,$(C_SRCS))
C_DEPS  := $(C_OBJS:.o=.d)

.PHONY: all check-lines test bootstrap update-seed build-c test-c install clean

all: $(TARGET)

$(SEED_BIN): $(SEED_C)
	@mkdir -p $(dir $@)
	$(CC) -std=c11 -fwrapv -O2 $< -o $@

$(TARGET): $(SEED_BIN) $(NC_SRCS)
	@mkdir -p $(dir $@)
	./$(SEED_BIN) build src/main.nc -o $@ -O2

check-lines:
	@sh scripts/check_lines.sh

test: check-lines $(TARGET)
	SKIP_C_UNIT=1 sh tests/run_tests.sh

bootstrap: $(TARGET)
	@mkdir -p $(BUILD)
	./$(TARGET) gen src/main.nc -o $(BUILD)/neoc_stage2.c
	$(CC) -std=c11 -fwrapv -O2 $(BUILD)/neoc_stage2.c -o $(BUILD)/neoc_stage2
	./$(BUILD)/neoc_stage2 gen src/main.nc -o $(BUILD)/neoc_stage3.c
	cmp -s $(BUILD)/neoc_stage2.c $(BUILD)/neoc_stage3.c
	@echo "bootstrap: stage2.c == stage3.c (byte-identical fixpoint)"
	NEOC=./$(BUILD)/neoc_stage2 SKIP_C_UNIT=1 sh tests/run_tests.sh
	@echo "bootstrap: FULL TEST SUITE PASSED ON STAGE2"

update-seed: $(TARGET)
	@mkdir -p $(dir $(SEED_C))
	./$(TARGET) gen src/main.nc -o $(SEED_C)
	@echo "update-seed: wrote $(SEED_C)"

build-c: $(C_TARGET)

$(C_TARGET): $(C_OBJS)
	@mkdir -p $(dir $@)
	$(CC) $(C_OBJS) -o $@ $(LDFLAGS)

$(BUILD)/obj_c/%.o: src_c/%.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -MMD -MP -c $< -o $@

test-c: check-lines $(C_TARGET)
	NEOC=./$(C_TARGET) ONLY_C_UNIT=1 sh tests/run_tests.sh

install: $(TARGET)
	install -d $(PREFIX)/bin $(PREFIX)/share/neoc/stdlib/neo
	install -m 755 $(TARGET) $(PREFIX)/bin/neoc
	install -m 644 stdlib/neo/*.nc $(PREFIX)/share/neoc/stdlib/neo/

clean:
	rm -rf $(BUILD) tests/tmp

-include $(C_DEPS)
