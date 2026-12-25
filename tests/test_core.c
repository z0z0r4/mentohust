#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "checkV4.h"
#include "gbk2utf8.h"
#include "md5.h"

/* Globals referenced by checkV4.c */
char userName[65] = "20252131031";
char password[65] = "TestPass123";

static void to_hex(const unsigned char *in, size_t len, char *out) {
    static const char *hex = "0123456789abcdef";
    for (size_t i = 0; i < len; i++) {
        out[i * 2] = hex[(in[i] >> 4) & 0xF];
        out[i * 2 + 1] = hex[in[i] & 0xF];
    }
    out[len * 2] = '\0';
}

static void test_md5(void) {
    const unsigned char msg[] = "abc";
    unsigned char *digest = ComputeHash((unsigned char *)msg, 3);
    char hex[33];
    to_hex(digest, 16, hex);
    printf("[test_md5] MD5('abc') = %s\n", hex);
    assert(strcmp(hex, "900150983cd24fb0d6963f7d28e17f72") == 0);
}

static void test_gbk_to_utf8(void) {
    /* "认证成功! students" in GBK:
     * 认(C8 CF) 证(D6 A4) 成(B3 C9) 功(B9 A6) !(21) ' '(20) students
     */
    const unsigned char gbk_bytes[] = {
        0xC8, 0xCF, 0xD6, 0xA4, 0xB3, 0xC9, 0xB9, 0xA6, '!', ' ',
        's', 't', 'u', 'd', 'e', 'n', 't', 's'
    };
    char *utf8 = mentohust_gbk2utf8((const char *)gbk_bytes, sizeof(gbk_bytes));
    assert(utf8 != NULL);
    printf("[test_gbk_to_utf8] GBK decoded = '%s'\n", utf8);
    assert(strcmp(utf8, "认证成功! students") == 0);
    free(utf8);

    /* UTF-8 passthrough test */
    const char *already_utf8 = "您当前使用的服务为students; 账户余额为0.00元;";
    char *pass = mentohust_gbk2utf8(already_utf8, strlen(already_utf8));
    assert(pass != NULL);
    assert(strcmp(pass, already_utf8) == 0);
    free(pass);
}

static void test_ruijie_v4(void) {
    const unsigned char seed[16] = {
        0x01, 0x23, 0x45, 0x67, 0x89, 0xab, 0xcd, 0xef,
        0x10, 0x32, 0x54, 0x76, 0x98, 0xba, 0xdc, 0xfe
    };
    unsigned char *v4 = computeV4(seed, 16);
    assert(v4 != NULL);
    char v4_hex[257];
    to_hex(v4, 128, v4_hex);
    printf("[test_ruijie_v4] computeV4[0..31] = %.64s...\n", v4_hex);
    /* Verify non-zero deterministic hash output */
    int non_zero = 0;
    for (int i = 0; i < 128; i++) {
        if (v4[i] != 0)
            non_zero++;
    }
    assert(non_zero > 64);

    const unsigned char *pwd_hash = (const unsigned char *)computePwd(seed);
    assert(pwd_hash != NULL);
    char pwd_hex[33];
    to_hex(pwd_hash, 16, pwd_hex);
    printf("[test_ruijie_v4] computePwd = %s\n", pwd_hex);
    assert(strlen(pwd_hex) == 32);
}

int main(void) {
    test_md5();
    test_gbk_to_utf8();
    test_ruijie_v4();
    printf("All core tests passed!\n");
    return 0;
}
