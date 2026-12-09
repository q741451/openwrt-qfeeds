# Makefile, 2012-06-15 T1738

NAME        = find
VERSION     = 1.0.0
RELEASE     = 01

BIN         = $(NAME)
OBJS        = $(patsubst %.c,%.o,$(wildcard $(SRC_DIR)/*.c))

# Folders
SRC_DIR     = .

# Flags
CFLAGS     += -Wall

.PHONY: all clean

all: $(BIN)

$(BIN): $(OBJS)
	$(CC) $(CPPFLAGS) $^ -o $@ $(LIBS) $(LDFLAGS)

%.o: %.c
	$(CC) $(CFLAGS) $(CPPFLAGS) -c $^ -o $@

clean:
	$(RM) $(OBJS) $(BIN)
