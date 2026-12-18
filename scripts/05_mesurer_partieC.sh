#!/usr/bin/env bash
# =============================================================================
#  05_mesurer_partieC.sh — Mesures de la Partie C (OpenMP, un seul nœud)
#   C1 : carrés, schedule(static) vs schedule(dynamic, chunk), threads C_THREADS
#   C2 : somme des carrés — seq, critical, atomic, reduction
#  Le nombre de threads est fixé UNIQUEMENT par OMP_NUM_THREADS.
#  -> resultats/brut/partieC.csv
#  Usage : ./scripts/05_mesurer_partieC.sh      (ou via slurm/job_partieC.sbatch)
# =============================================================================
set -uo pipefail
source "$(dirname "$0")/lib_commun.sh"
exiger_binaires c1_carres c2_somme
CSV="${RES}/brut/partieC.csv"
CL="$(coeurs_locaux)"
titre "Partie C — nœud $(hostname -s), ${CL} cœur(s)"

for n in ${C1_TAILLES}; do
    for t in ${C_THREADS}; do
        surch=non; [ "${t}" -gt "${CL}" ] && surch=oui
        info "C1 N=${n} : ${t} thread(s) static (surcharge=${surch})"
        mesurer "${CSV}" "${surch}" "${t}" "${BIN}/c1_carres" "${n}" static
        for ch in ${C1_CHUNKS_DYNAMIC}; do
            info "C1 N=${n} : ${t} thread(s) dynamic chunk=${ch}"
            mesurer "${CSV}" "${surch}" "${t}" "${BIN}/c1_carres" "${n}" dynamic "${ch}"
        done
    done
    info "C1 N=${n} : séquentiel (référence)"
    mesurer "${CSV}" non 1 "${BIN}/c1_carres" "${n}" seq
done

for n in ${C2_TAILLES}; do
    info "C2 N=${n} : séquentiel (référence)"
    mesurer "${CSV}" non 1 "${BIN}/c2_somme" "${n}" seq
    for t in ${C_THREADS}; do
        surch=non; [ "${t}" -gt "${CL}" ] && surch=oui
        for m in critical atomic reduction; do
            info "C2 N=${n} : ${m}, ${t} thread(s) (surcharge=${surch})"
            mesurer "${CSV}" "${surch}" "${t}" "${BIN}/c2_somme" "${n}" "${m}"
        done
    done
done
succes "Partie C terminée -> ${CSV}"
