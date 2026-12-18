# Derived from https://github.com/dreamsofcode-io/nixos-vps
# Copyright (c) 2026 Dreams of Code
# SPDX-License-Identifier: MIT
# Full license: ../LICENSES/nixos-vps-MIT.txt
{ ... }: {
  imports = import ../lib/import-directory.nix ./.;
}
