CC ?= cc
CFLAGS ?= -O2 -g -Wall -Wextra -Werror
PKG_CFLAGS := $(shell pkg-config --cflags sdl2)
PKG_LIBS := $(shell pkg-config --libs sdl2) -lvulkan -lm

all: vk4k-test

cube_vert.spv: cube.vert
	glslangValidator -V cube.vert -o $@

cube_frag.spv: cube.frag
	glslangValidator -V cube.frag -o $@

cube_vert_spv.c: cube_vert.spv
	xxd -i $< > $@

cube_frag_spv.c: cube_frag.spv
	xxd -i $< > $@

vk4k-test: vk4k.c cube_vert_spv.c cube_frag_spv.c cube.vert cube.frag
	$(CC) $(CFLAGS) $(PKG_CFLAGS) -o $@ vk4k.c cube_vert_spv.c cube_frag_spv.c $(PKG_LIBS)

clean:
	rm -f vk4k-test cube_vert.spv cube_frag.spv cube_vert_spv.c cube_frag_spv.c

.PHONY: all clean
