# Commands run by .github/workflows/asc-run.yml (push to branch asc-run).
set -e
python3 tools/asc_setup.py bundle
python3 tools/asc_products.py apply
python3 tools/asc_launch_setup.py apply
