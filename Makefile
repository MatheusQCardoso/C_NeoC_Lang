CC      ?= cc
CFLAGS  := -std=c11 -Wall -Wextra -Werror -O2 -Isrc
LDFLAGS ?=
BUILD   := build
TARGET  := $(BUILD)/neoc

SRCS    := $(shell [ -d src ] && find src -type f -name '*.c' | sort)
OBJS    := $(patsubst src/%.c,$(BUILD)/obj/%.o,$(SRCS))
DEPS    := $(OBJS:.o=.d)

.PHONY: all check-lines test bootstrap clean

all:
ifeq ($(strip $(SRCS)),)
	@echo "neoc: no C sources in src/ yet (ready for Milestone 1 / Phase 1.1)"
else
	@$(MAKE) --no-print-directory $(TARGET)
endif

$(TARGET): $(OBJS)
	@mkdir -p $(dir $@)
	$(CC) $(OBJS) -o $@ $(LDFLAGS)

$(BUILD)/obj/%.o: src/%.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -MMD -MP -c $< -o $@

check-lines:
	@sh scripts/check_lines.sh

test: check-lines
	@if [ -f tests/run_tests.sh ]; then \
		sh tests/run_tests.sh; \
	else \
		echo "test: no tests/run_tests.sh yet (OK)"; \
	fi

bootstrap: $(TARGET)
	@mkdir -p $(BUILD)
	./$(TARGET) build src_nc/main.nc -o $(BUILD)/neoc_stage1 -O2
	./$(BUILD)/neoc_stage1 gen src_nc/main.nc -o $(BUILD)/neoc_stage2.c
	$(CC) -std=c11 -fwrapv -O2 $(BUILD)/neoc_stage2.c -o $(BUILD)/neoc_stage2
	./$(BUILD)/neoc_stage2 gen src_nc/main.nc -o $(BUILD)/neoc_stage3.c
	cmp -s $(BUILD)/neoc_stage2.c $(BUILD)/neoc_stage3.c
	@echo "bootstrap: stage2.c == stage3.c (byte-identical fixpoint)"
	NEOC=./$(BUILD)/neoc_stage2 SKIP_C_UNIT=1 sh tests/run_tests.sh
	@echo "bootstrap: FULL TEST SUITE PASSED ON STAGE2"

clean:
	rm -rf $(BUILD) tests/tmp

-include $(DEPS)
