#!/bin/bash
# =============================================================================
#  job_partieA.sbatch — Mesures Partie A (np > cœurs alloués : --oversubscribe ajouté et signalé)
#  Soumission (depuis la RACINE du projet) : sbatch slurm/job_partieA.sbatch
#  Ressources : 2 nœuds × 1 CPU (valeurs écrasées par soumettre_tout.sh depuis config.sh) (partition debug du TP)
# =============================================================================
#SBATCH --job-name=hpc_partieA
#SBATCH --partition=debug
#SBATCH --nodes=2
#SBATCH --ntasks=2
#SBATCH --time=02:00:00
#SBATCH --output=resultats/slurm/%x-%j.out

cd "${SLURM_SUBMIT_DIR}" || exit 1
echo "Job ${SLURM_JOB_ID} sur ${SLURM_JOB_NODELIST} — $(date)"
echo "Tâches : ${SLURM_NTASKS}"
./scripts/03_mesurer_partieA.sh
