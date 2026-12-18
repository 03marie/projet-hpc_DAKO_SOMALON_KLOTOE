#!/usr/bin/env bash
# =============================================================================
#  01_compiler.sh — Compile toutes les versions avec le même niveau d'optimisation
#  Usage : ./scripts/01_compiler.sh [OPT]      (OPT par défaut : -O2)
#  Les binaires sont placés dans bin/ (dans le partage NFS => visibles partout).
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/lib_commun.sh"
OPT="${1:--O2}"

titre "Compilation (${OPT})"
cd "${RACINE}"
make clean >/dev/null
make OPT="${OPT}" 2>&1 | tee "${RES}/env/compilation.log"

titre "Binaires produits"
for b in ps_seq ps_master_worker ps_scatterv_reduce matrice_seq matrice_omp matrice_mpi matrice_hybride c1_carres c2_somme hello_mpi; do
    [ -x "${BIN}/$b" ] && succes "$b" || mourir "$b manquant"
done
echo "OPT=${OPT}" > "${RES}/env/options_compilation.txt"
echo "CC=$(gcc --version | head -1)" >> "${RES}/env/options_compilation.txt"
echo "MPICC=$(mpicc --showme) " >> "${RES}/env/options_compilation.txt"
echo
info "Étape suivante : ./scripts/02_valider.sh"
