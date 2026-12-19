# Smoke test: a program linked with the shared library reports 5.9.1 and
# computes SHA-256 of "abc", the calls Landin's comparison makes through it.
{ runCommandCC, wolfssl }:

runCommandCC "wolfssl-test" { } ''
  set -eu
  cat > test.c <<'C'
  #include <stdio.h>
  #include <string.h>
  #include <wolfssl/options.h>
  #include <wolfssl/ssl.h>
  #include <wolfssl/wolfcrypt/sha256.h>
  int main(void) {
      unsigned char d[32];
      static const unsigned char want[4] = {0xba, 0x78, 0x16, 0xbf};
      if (strcmp(wolfSSL_lib_version(), "${wolfssl.version}") != 0) return 1;
      if (wc_Sha256Hash((const unsigned char *)"abc", 3, d) != 0) return 2;
      return memcmp(d, want, 4) != 0;
  }
  C
  $CC test.c -I${wolfssl.dev}/include -L${wolfssl.lib}/lib -lwolfssl -o test
  LD_LIBRARY_PATH=${wolfssl.lib}/lib ./test
  touch $out
''
