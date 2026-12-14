# Commands run by .github/workflows/asc-run.yml (push to branch asc-run).
set -e
python3 tools/asc_launch_setup.py age-only
python3 tools/asc_products.py inspect
