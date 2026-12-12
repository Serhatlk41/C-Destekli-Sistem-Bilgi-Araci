CC = gcc
CFLAGS = -O2 -std=c17 -Wall -Wextra -Wpedantic
CPPFLAGS = -D_FILE_OFFSET_BITS=64
PROGRAM = build/nabiz-olcum

.PHONY: all test clean
.DELETE_ON_ERROR:

all: $(PROGRAM)

$(PROGRAM): src/olcum.c Makefile | build
	$(CC) $(CPPFLAGS) $(CFLAGS) $(LDFLAGS) -o $@ $< $(LDLIBS)

build:
	mkdir -p $@

test: all
	bash test/dogrula.sh

clean:
	rm -f -- $(PROGRAM)
