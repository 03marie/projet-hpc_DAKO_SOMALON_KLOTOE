#!/bin/bash
# =============================================================================
#  job_partieC.sbatch — Mesures Partie C (OpenMP pur : UN seul nœud)
#  Soumission (depuis la RACINE du projet) : sbatch slurm/job_partieC.sbatch
#  Le nœud entier est réservé (--exclusive) pour que les threads OpenMP
#  disposent de tous ses cœurs ; au-delà, la surcharge est signalée.
# =============================================================================
#SBATCH --job-name=hpc_partieC
#SBATCH --partition=debug
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --exclusive
#SBATCH --time=02:00:00
#SBATCH --output=resultats/slurm/%x-%j.out

cd "${SLURM_SUBMIT_DIR}" || exit 1
echo "Job ${SLURM_JOB_ID} sur ${SLURM_JOB_NODELIST} — $(date) — $(nproc) cœurs"
./scripts/05_mesurer_partieC.sh
