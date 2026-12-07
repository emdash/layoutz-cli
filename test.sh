#!/usr/bin/env bash

find tests/ -name '*.json' | xargs jq -c '.' -- | cabal run
