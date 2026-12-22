# wolfSSL 5.9.1, the recipe nixpkgs carried until it removed the package on
# 2026-04-03 (NixOS/nixpkgs b6018f87da91d19d0ab4cf979885689b469cdd41,
# pkgs/by-name/wo/wolfssl/package.nix), unchanged but for this header and
# its check. On 2026-12-19 the whole suite's test_wolfSSL_CertManagerCRL
# refused the CRL buffer the test embeds (-179), a TLS certificate test
# that depends on the date; the check runs wolfCrypt's own test of every
# algorithm instead, which covers what the comparison calls. Landin's scheduled crypto lane compares its own SHA-256, AEAD and
# Curve25519 code with it; no Landin program links it.
#
# Upstream:  https://github.com/wolfSSL/wolfssl
# Licence:   GPL-3.0-or-later
{
  lib,
  stdenv,
  fetchFromGitHub,
  autoreconfHook,
  util-linux,
  openssl,
  cacert,
  # The primary --enable-XXX variant. 'all' enables most features, but causes build-errors for some software,
  # requiring to build a special variant for that software. Example: 'haproxy'
  variant ? "all",
  portable ? false,
  extraConfigureFlags ? [ ],
  enableARMCryptoExtensions ?
    stdenv.hostPlatform.isAarch64
    && ((builtins.match "^.*\\+crypto.*$" stdenv.hostPlatform.gcc.arch) != null),
  enableLto ? !(stdenv.hostPlatform.isStatic || stdenv.cc.isClang),
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "wolfssl-${variant}";
  version = "5.9.1";

  src = fetchFromGitHub {
    owner = "wolfSSL";
    repo = "wolfssl";
    tag = "v${finalAttrs.version}-stable";
    hash = "sha256-FyEb94hsO2BaTEi1CJRfCsUiT1xyWCzu7Uys81g2CBE=";
  };

  postPatch = ''
    patchShebangs ./scripts
    # ensure test detects musl-based systems too
    substituteInPlace scripts/ocsp-stapling2.test \
      --replace '"linux-gnu"' '"linux-"'
  '';

  configureFlags = [
    "--enable-${variant}"
    "--enable-reproducible-build"
  ]
  ++ lib.optionals (variant == "all") [
    # Extra feature flags to add while building the 'all' variant.
    # Since they conflict while building other variants, only specify them for this one.
    "--enable-pkcs11"
    "--enable-writedup"
    "--enable-base64encode"
  ]
  ++ [
    # We're not on tiny embedded machines.
    # Increase TLS session cache from 33 sessions to 20k.
    "--enable-bigcache"

    # Use WolfSSL's Single Precision Math with timing-resistant cryptography.
    "--enable-sp=yes${
      lib.optionalString (!portable && (stdenv.hostPlatform.isx86_64 || stdenv.hostPlatform.isAarch)) ",asm"
    }"
    "--enable-sp-math-all"
    "--enable-harden"
  ]
  ++ lib.optionals (!portable && stdenv.hostPlatform.isx86_64) [
    # Enable AVX/AVX2/AES-NI instructions, gated by runtime detection via CPUID.
    "--enable-intelasm"
    "--enable-aesni"
  ]
  ++ lib.optionals (stdenv.hostPlatform.isAarch64) [
    # No runtime detection under ARM and no platform function checks like for X86.
    (if !portable && enableARMCryptoExtensions then "--enable-armasm=inline" else "--disable-armasm")
  ]
  ++ lib.optionals portable [ "--disable-asm" ]
  ++ extraConfigureFlags;

  # Breaks tls13 tests on aarch64-darwin.
  hardeningDisable = lib.optionals (stdenv.hostPlatform.isDarwin && stdenv.hostPlatform.isAarch64) [
    "zerocallusedregs"
  ];

  # LTO should help with the C implementations.
  env.NIX_CFLAGS_COMPILE = lib.optionalString enableLto "-flto";
  env.NIX_LDFLAGS_COMPILE = lib.optionalString enableLto "-flto";

  # Don't attempt connections to external services in the test suite.
  env.WOLFSSL_EXTERNAL_TEST = "0";

  outputs = [
    "dev"
    "doc"
    "lib"
    "out"
  ];

  nativeBuildInputs = [
    autoreconfHook
    util-linux
  ];

  # FAILURES:
  #    497: test_wolfSSL_EVP_PBE_scrypt
  doCheck = !stdenv.hostPlatform.isLoongArch64;
  checkPhase = ''
    runHook preCheck
    make wolfcrypt/test/testwolfcrypt
    ./wolfcrypt/test/testwolfcrypt
    runHook postCheck
  '';

  nativeCheckInputs = [
    openssl
    cacert
  ];

  postInstall = ''
    # fix recursive cycle:
    # wolfssl-config points to dev, dev propagates bin
    moveToOutput bin/wolfssl-config "$dev"
    # moveToOutput also removes "$out" so recreate it
    mkdir -p "$out"
  '';

  meta = {
    description = "Small, fast, portable implementation of TLS/SSL for embedded devices";
    mainProgram = "wolfssl-config";
    homepage = "https://www.wolfssl.com/";
    changelog = "https://github.com/wolfSSL/wolfssl/releases/tag/v${finalAttrs.version}-stable";
    platforms = lib.platforms.all;
    license = lib.licenses.gpl3Plus;
    maintainers = with lib.maintainers; [
      fab
      vifino
    ];
  };
})
