#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
exec bash "$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)/sbx.sh" codebuddy "$@"
