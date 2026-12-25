# Portable standalone Makefile for MentoHUST (for OpenWrt SDK & direct make builds)
CC      ?= cc
PREFIX  ?= /usr
BINDIR  ?= $(PREFIX)/bin
ETCDIR  ?= /etc
MANDIR  ?= $(PREFIX)/share/man/man1

VERSION ?= 0.4.0
PCAP_MODE ?= direct

CFLAGS  ?= -O2
override CFLAGS += -Isrc -Wall -Wextra -Wno-unused-parameter -Wno-sign-compare -fno-strict-aliasing \
                   -D_DEFAULT_SOURCE -D_BSD_SOURCE -D_DARWIN_C_SOURCE \
                   -DNO_NOTIFY -DVERSION=\"$(VERSION)\" \
                   -DPACKAGE_BUGREPORT=\"https://github.com/z0z0r4/mentohust/issues\"

UNAME_S := $(shell uname -s 2>/dev/null || echo Linux)
ifeq ($(UNAME_S),Darwin)
override CFLAGS += -DMAC_OS
endif

ifeq ($(PCAP_MODE),direct)
override CFLAGS += -DNO_DYLOAD -DHAVE_PCAP_H
override LDLIBS += -lpcap
else
ifneq ($(UNAME_S),Darwin)
override LDLIBS += -ldl
endif
endif

ifeq ($(STATIC),1)
override LDFLAGS += -static
endif

SRCS := src/mentohust.c \
        src/myini.c \
        src/md5.c \
        src/mycheck.c \
        src/dlfunc.c \
        src/myfunc.c \
        src/gbk2utf8.c \
        src/mystate.c \
        src/myconfig.c \
        src/byte_order.c \
        src/checkV4.c \
        src/rjmd5.c \
        src/rjripemd128.c \
        src/rjsha1.c \
        src/rjtiger.c \
        src/rjtiger_sbox.c \
        src/rjwhirlpool.c \
        src/rjwhirlpool_sbox.c

OBJS := $(SRCS:.c=.o)

.PHONY: all clean install

all: mentohust

mentohust: $(OBJS)
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $(OBJS) $(LDLIBS)

install: mentohust
	install -d $(DESTDIR)$(BINDIR) $(DESTDIR)$(ETCDIR) $(DESTDIR)$(MANDIR)
	install -m 0755 mentohust $(DESTDIR)$(BINDIR)/mentohust
	install -m 0600 src/mentohust.conf $(DESTDIR)$(ETCDIR)/mentohust.conf
	install -m 0644 mentohust.1 $(DESTDIR)$(MANDIR)/mentohust.1

clean:
	rm -f mentohust $(OBJS)
