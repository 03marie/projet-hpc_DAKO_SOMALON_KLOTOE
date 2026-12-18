#!/bin/bash
# =============================================================================
#  job_partieB.sbatch — Mesures Partie B (séquentiel, OpenMP, MPI, hybride)
#  Soumission (depuis la RACINE du projet) : sbatch slurm/job_partieB.sbatch
#  Ressources : 2 nœuds × 1 CPU (valeurs écrasées par soumettre_tout.sh depuis config.sh) (partition debug du TP)
# =============================================================================
#SBATCH --job-name=hpc_partieB
#SBATCH --partition=debug
#SBATCH --nodes=2
#SBATCH --ntasks=2
#SBATCH --exclusive
#SBATCH --time=02:00:00
#SBATCH --output=resultats/slurm/%x-%j.out

cd "${SLURM_SUBMIT_DIR}" || exit 1
echo "Job ${SLURM_JOB_ID} sur ${SLURM_JOB_NODELIST} — $(date)"
echo "Tâches : ${SLURM_NTASKS}"
./scripts/04_mesurer_partieB.sh
