CC = gcc
CFLAGS = -Wall -Wextra -g -O2

BUILD_DIR = build
TARGET = $(BUILD_DIR)/ame_sim

SRCS = main.c matmul.c instructions_model.c

OBJS = $(patsubst %.c, $(BUILD_DIR)/%.o, $(SRCS))
HEADERS = ame.h test_config.h


.PHONY: all clean run

all: $(TARGET)

$(TARGET): $(OBJS)
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) -o $@ $^

$(BUILD_DIR)/%.o: %.c $(HEADERS)
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) -c $< -o $@

run: $(TARGET)
	./$(TARGET)

clean:
	rm -rf $(BUILD_DIR)