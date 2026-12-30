#!/bin/sh
# Writes a release version into every file that carries it. Run from the repository root:
#
#   scripts/bump-version.sh <version> [patch|minor|major]
#
# Both release paths run it: the monorepo release tooling and .github/workflows/release-draft.yml. Each then updates
# CHANGELOG.md and opens the release pull request. The bump type is accepted for a common interface and not needed
# here. Works with GNU and BSD sed.
set -eu

usage() {
	echo "usage: $0 <version> [patch|minor|major], where <version> is like 1.2.3" >&2
	exit 2
}

VERSION="${1:-}"
# Anything but digits and dots (a newline included) is refused before any file is touched.
case "${VERSION}" in
"" | *[!0-9.]*) usage ;;
*) ;;
esac
# X.Y.Z, each part a number with no leading zero, as the release tooling's own check.
printf '%s' "${VERSION}" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' || usage

fail() {
	echo "$0: ${1}" >&2
	exit 1
}

# sed -i differs between GNU and BSD sed, so the file is rewritten through a temporary copy, removed if sed fails.
tmp="pubspec.yaml.bump.$$"
if ! sed -e "s/^version: .*\$/version: ${VERSION}/" pubspec.yaml >"${tmp}"; then
	rm -f "${tmp}"
	exit 1
fi
mv "${tmp}" pubspec.yaml
# The package's version is the top-level "version:" key; `flutter pub publish` reads it.
grep -q "^version: ${VERSION}\$" pubspec.yaml || fail "could not set the version in pubspec.yaml"

PLUGIN=ios/mparticle_flutter_sdk/Sources/mparticle_flutter_sdk/MparticleFlutterSdkPlugin.swift
tmp="${PLUGIN}.bump.$$"
if ! sed -e "s/^\([[:space:]]*static let wrapperSdkVersion = \)\"[^\"]*\"\$/\1\"${VERSION}\"/" "${PLUGIN}" >"${tmp}"; then
	rm -f "${tmp}"
	exit 1
fi
mv "${tmp}" "${PLUGIN}"
grep -q "^[[:space:]]*static let wrapperSdkVersion = \"${VERSION}\"\$" "${PLUGIN}" ||
	fail "could not set wrapperSdkVersion in ${PLUGIN}"

EXAMPLE_LOCK=example/pubspec.lock
PLUGIN_ENTRY='/^  mparticle_flutter_sdk:$/,/^  [^ ]/'
tmp="${EXAMPLE_LOCK}.bump.$$"
if ! sed -e "${PLUGIN_ENTRY}s/^    version: .*\$/    version: \"${VERSION}\"/" "${EXAMPLE_LOCK}" >"${tmp}"; then
	rm -f "${tmp}"
	exit 1
fi
mv "${tmp}" "${EXAMPLE_LOCK}"
sed -n -e "${PLUGIN_ENTRY}p" "${EXAMPLE_LOCK}" | grep -q "^    version: \"${VERSION}\"\$" ||
	fail "could not set the plugin's version in ${EXAMPLE_LOCK}"

# VERSION last: it is the file that starts a release (Release – Tag runs when it changes), so it changes only once
# everything else has.
printf '%s\n' "${VERSION}" >VERSION
