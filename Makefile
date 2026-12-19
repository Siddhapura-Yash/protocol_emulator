VERILATOR ?= verilator
JOBS ?= 4

TOP := tb_protocol_emulator
TB := tb/$(TOP).sv
RTL := $(wildcard rtl/*.sv)
BIN := build/obj/V$(TOP)

.PHONY: all test lint verilator waves clean

all: lint test

lint:
	$(VERILATOR) --lint-only -Wall --top-module tt_um_protocol_emulator $(RTL)

$(BIN): $(RTL) $(TB) Makefile
	mkdir -p build
	$(VERILATOR) --binary --timing --trace -j $(JOBS) -CFLAGS "-std=c++20" \
		--Mdir build/obj --top-module $(TOP) $(RTL) $(TB)

test verilator: $(BIN)
	./$(BIN)

waves: $(BIN)
	./$(BIN) +vcd

clean:
	rm -rf build
