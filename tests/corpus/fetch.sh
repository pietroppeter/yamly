#!/bin/sh
# Gets the corpora, pinned, into tests/corpus/ (not committed):
# - yts, yts-src: the YAML test suite (data branch, and main for the tags)
# - real/*: real files (GitHub's starter workflows, Kubernetes examples, docker's
#   awesome-compose, linguist's languages.yml), and NimYAML to compare with
# Then:
#   nim r -d:release -p:src tests/corpus/yts.nim tests/corpus/yts tests/corpus/yts-src/src
#   nim r -d:release -p:src -d:nimyaml -p:tests/corpus/nimyaml tests/corpus/real.nim tests/corpus/real
set -e
cd "$(dirname "$0")"
get() { # dir repo commit
  [ -d "$1" ] && return
  git init -q "$1"
  git -C "$1" fetch -q --depth 1 "https://github.com/$2" "$3"
  git -C "$1" checkout -q FETCH_HEAD
}
get yts yaml/yaml-test-suite 6ad3d2c62885d82fc349026c136ef560838fdf3d       # branch "data"
get yts-src yaml/yaml-test-suite da267a5c4782e7361e82889e76c0dc7df0e1e870   # main
get nimyaml flyx/NimYAML dca6ab750e947e6de7d112830759e6bbeef10467           # 2.3.0
mkdir -p real
get real/starter-workflows actions/starter-workflows e3c451d60f119b71caebf13c98ac45da6e15b4b7
get real/kubernetes-examples kubernetes/examples 22934a040acbb0c0aa103023ccbd871507bf17f6
get real/awesome-compose docker/awesome-compose 2fee7d3e736cd8a6576bdbc8ac8b85508b5f5959
[ -f real/languages.yml ] || curl -sSfL -o real/languages.yml \
  https://raw.githubusercontent.com/github-linguist/linguist/ebda35ed17a8c60935e25f0a9845507b1417e479/lib/linguist/languages.yml
