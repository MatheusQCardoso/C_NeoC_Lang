CC      ?= cc
CFLAGS  := -std=c11 -Wall -Wextra -Werror -O2 -Isrc
LDFLAGS ?=
BUILD   := build
TARGET  := $(BUILD)/neoc

SRCS    := $(shell [ -d src ] && find src -type f -name '*.c' | sort)
OBJS    := $(patsubst src/%.c,$(BUILD)/obj/%.o,$(SRCS))
DEPS    := $(OBJS:.o=.d)

.PHONY: all check-lines test clean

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

clean:
	rm -rf $(BUILD) tests/tmp

-include $(DEPS)
