#!/usr/bin/env bash
# =============================================================================
#  02_valider.sh — Validation de la CORRECTION de toutes les versions
#  (à faire avant toute mesure de performance, cf. protocole du sujet)
#
#   Partie A : N=100 avec 4 workers (blocs de 25), N=10 avec 3 workers (reste)
#   Partie B : N=4 (affichage des matrices) + vérification COMPLÈTE à N=128
#   Partie C : démonstration de la course (nosync), private, firstprivate,
#              et vérification des versions critical / atomic / reduction
#
#  Usage : ./scripts/02_valider.sh        (exécution directe ou dans un job)
#  Journal : resultats/validation/validation_<date>.log
# =============================================================================
set -uo pipefail
source "$(dirname "$0")/lib_commun.sh"
exiger_binaires ps_seq ps_master_worker ps_scatterv_reduce matrice_seq matrice_omp matrice_mpi matrice_hybride c1_carres c2_somme

mkdir -p "${RES}/validation"
JOURNAL="${RES}/validation/validation_$(horodatage).log"
exec > >(tee -a "${JOURNAL}") 2>&1
NB_OK=0; NB_KO=0

# verifier_cas <description> <OMP_NUM_THREADS> <commande...>
verifier_cas() {
    local desc="$1" nth="$2"; shift 2
    echo; echo "${C_GRAS}--- ${desc}${C_RAZ}"
    echo "\$ OMP_NUM_THREADS=${nth} $*"
    local out
    out="$(OMP_NUM_THREADS="${nth}" timeout 300 "$@" 2>&1)"; local code=$?
    echo "${out}"
    if [ $code -eq 0 ] && ! echo "${out}" | grep -q '^RESULT .*correct=0' && echo "${out}" | grep -q '^RESULT'; then
        succes "${desc}"; NB_OK=$((NB_OK+1))
    else
        erreur "${desc} (code ${code})"; NB_KO=$((NB_KO+1))
    fi
}

titre "Partie A — produit scalaire"
verifier_cas "A séquentiel N=100" 1 "${BIN}/ps_seq" 100
construire_mpirun 5
verifier_cas "A Master/Worker N=100, 4 workers (25 éléments chacun)" 1 "${MPIRUN[@]}" "${BIN}/ps_master_worker" 100
construire_mpirun 4
verifier_cas "A Master/Worker N=10, 3 workers (reste : blocs 4,3,3)" 1 "${MPIRUN[@]}" "${BIN}/ps_master_worker" 10
construire_mpirun 5
verifier_cas "A Scatterv/Reduce N=100, 4 workers" 1 "${MPIRUN[@]}" "${BIN}/ps_scatterv_reduce" 100
construire_mpirun 3
verifier_cas "A Scatterv/Reduce N=1000001, 2 workers (64 bits)" 1 "${MPIRUN[@]}" "${BIN}/ps_scatterv_reduce" 1000001

titre "Partie B — produit matriciel"
verifier_cas "B séquentiel N=4" 1 "${BIN}/matrice_seq" 4 complet
verifier_cas "B OpenMP N=4, 2 threads" 2 "${BIN}/matrice_omp" 4 complet
construire_mpirun 2
verifier_cas "B MPI N=4, 2 processus" 1 "${MPIRUN[@]}" "${BIN}/matrice_mpi" 4 complet
construire_mpirun 3
verifier_cas "B MPI N=4, 3 processus (lignes inégales)" 1 "${MPIRUN[@]}" "${BIN}/matrice_mpi" 4 complet
construire_mpirun 2
verifier_cas "B hybride N=4, 2 processus x 2 threads" 2 "${MPIRUN[@]}" "${BIN}/matrice_hybride" 4 complet
verifier_cas "B OpenMP N=128 vérification complète" 2 "${BIN}/matrice_omp" 128 complet
construire_mpirun 2
verifier_cas "B hybride N=128 vérification complète" 2 "${MPIRUN[@]}" "${BIN}/matrice_hybride" 128 complet

titre "Partie C — OpenMP"
verifier_cas "C1 carrés N=100000 (seq/static/dynamic)" 2 "${BIN}/c1_carres" 100000 tous 1
for m in seq critical atomic reduction; do
    verifier_cas "C2 ${m} N=100000" 2 "${BIN}/c2_somme" 100000 "${m}"
done

titre "Partie C — démonstrations (résultat FAUX attendu)"
# N grand : sur 1 cœur, les threads alternent par tranches de quelques ms ; il faut
# que la boucle dure plus longtemps qu'une tranche pour que la course apparaisse.
nth=4
for m in nosync private firstprivate; do
    echo; echo "${C_GRAS}--- démonstration ${m} (${nth} threads, N=20 000 000)${C_RAZ}"
    OMP_NUM_THREADS="${nth}" "${BIN}/c2_somme" 20000000 "${m}" 5 | grep -v '^RESULT'
done

titre "Bilan de validation"
echo "  ${NB_OK} cas corrects, ${NB_KO} cas en erreur — journal : ${JOURNAL}"
[ "${NB_KO}" -eq 0 ] && { succes "Toutes les versions sont correctes. Étape suivante : mesures (03/04/05 ou slurm/soumettre_tout.sh)"; exit 0; }
exit 1
