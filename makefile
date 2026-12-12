CC := odin
BUILD ?= DEBUG

C_FLAGS := -vet -min-link-libs -strict-style -disallow-do -microarch:native
C_DEFINES :=
OPT := none

ifeq ($(BUILD),DEBUG)
	C_FLAGS += -debug
else ifeq ($(BUILD), RELEASE)
	OPT = speed
endif

MOLD_EXISTS := $(shell command -v mold 2> /dev/null)

ifneq ($(MOLD_EXISTS),)
    C_FLAGS += -linker:mold
endif

.PHONY: basic_scene basic_window bunnymark

basic_scene: init
	$(CC) build examples/basic_scene/ -out:build/basic_scene $(C_FLAGS) $(C_DEFINES) -o:$(OPT)

	build/basic_scene

basic_window: init
	$(CC) build examples/basic_window/ -out:build/basic_window $(C_FLAGS) $(C_DEFINES) -o:$(OPT)

	build/basic_window

bunnymark: init
	(cd modules/bunnymark && zip -r ../../mods/bunnymark.smod .)

	$(CC) build examples/bunnymark/ -out:build/bunnymark $(C_FLAGS) $(C_DEFINES) -o:$(OPT)

	build/bunnymark

cube: init
	(cd modules/cube && zip -r ../../mods/cube.smod .)

	$(CC) build examples/cube/ -out:build/cube $(C_FLAGS) $(C_DEFINES) -o:$(OPT)

	build/cube

init:
	rm -rf build/
	rm -f mods/*.smod

	mkdir -p build
	mkdir -p mods
