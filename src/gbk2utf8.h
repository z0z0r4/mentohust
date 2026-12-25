/*
 * gbk2utf8.h - Zero-dependency GBK/GB2312 to UTF-8 conversion (with UTF-8 passthrough)
 */
#ifndef MENTOHUST_GBK2UTF8_H
#define MENTOHUST_GBK2UTF8_H

#include <stddef.h>

char *mentohust_gbk2utf8(const char *src, size_t srclen);

#endif /* MENTOHUST_GBK2UTF8_H */
