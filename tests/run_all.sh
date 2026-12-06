#!/usr/bin/env bash
cd "$(dirname "$0")/.."
bash tests/test_stop_web.sh
bash tests/test_drift.sh
bash tests/test_bad_deploy.sh
echo; echo "Results: tests/results/results.csv"
