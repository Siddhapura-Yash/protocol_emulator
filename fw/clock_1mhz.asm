// Generate a 1 MHz square wave on GPIO 0 from a 60 MHz core clock (30 clocks high + 30 clocks low).
//
// Host setup before START (CSR addresses are in REFERENCE.md):
//   PROGRAM_LENGTH (04) = 3
//   INITIAL_OUT    (06) = 0x00
//   INITIAL_DIR    (07) = 0x01   GPIO 0 is an output (the program has no `dir` instruction)

clock_loop:
    pin 0, 1          d=30      // high for 30 clocks
    pin 0, 0          d=28      // low for 28 clocks ...
    br always, clock_loop d=2   // ... + 2 for the branch = 30 clocks low
