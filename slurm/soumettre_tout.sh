#!/usr/bin/env bash
# =============================================================================
#  soumettre_tout.sh — Soumet la chaîne complète à SLURM :
#     validation -> partie A -> partie B -> partie C (en série, si validation OK)
#  Usage : ./slurm/soumettre_tout.sh   (depuis n'importe où, sur le master)
#  Suivi : squeue -u $USER   |   tail -f resultats/slurm/*.out
# =============================================================================
set -euo pipefail
RACINE="$(cd "$(dirname "$0")/.." && pwd)"
cd "${RACINE}"
mkdir -p resultats/slurm
[ -x bin/matrice_hybride ] || { echo "Binaires absents : lancez ./scripts/01_compiler.sh"; exit 1; }

# shellcheck source=../config.sh
RACINE="${RACINE}" source config.sh
RES_SLURM=(--nodes="${SLURM_NOEUDS}" --ntasks="${SLURM_TACHES}")
echo "Ressources par job MPI : ${SLURM_NOEUDS} nœud(s), ${SLURM_TACHES} tâche(s)"

v=$(sbatch --parsable "${RES_SLURM[@]}" slurm/job_validation.sbatch)
echo "Validation : job ${v}"
# Jobs enchaînés UN PAR UN (jamais deux mesures en même temps sur le cluster)
prec="${v}"; dep="afterok"
for p in A B C; do
    if [ "${p}" = C ]; then opts=(); else opts=("${RES_SLURM[@]}"); fi
    j=$(sbatch --parsable "${opts[@]}" --dependency=${dep}:${prec} slurm/job_partie${p}.sbatch)
    echo "Partie ${p}   : job ${j} (après le job ${prec})"
    prec="${j}"; dep="afterany"
done
echo
echo "Suivi :  squeue -u \$USER     |    tail -f resultats/slurm/*.out"
echo "Quand tout est terminé :  python3 scripts/07_analyser.py"
