# --- Configuration ---
# Name of your input source file (without the .asm extension)
TARGET   = matrix

ASM      = nasm
ASMFLAGS = -f elf64
LD       = ld
LDFLAGS  =

# --- Build Rules ---
all: $(TARGET)

# Link the object file into the final native executable binary
$(TARGET): $(TARGET).o
	$(LD) $(LDFLAGS) $(TARGET).o -o $(TARGET)

# Compile the raw assembly source code into a 64-bit ELF object file
$(TARGET).o: $(TARGET).nasm
	$(ASM) $(ASMFLAGS) $(TARGET).nasm -o $(TARGET).o

# --- Utility Commands ---
# Run the application immediately after compiling it
run: $(TARGET)
	./$(TARGET)

# Clean up build artifacts to keep your directory workspace spotless
clean:
	rm -f $(TARGET) $(TARGET).o

.PHONY: all run clean

