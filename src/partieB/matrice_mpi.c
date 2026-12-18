/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * Partie B.3 — Version MPI pure : Scatterv (lignes de A), Bcast (B),
 * Gatherv (C). Tous les rangs participent au calcul.
 * Usage : mpirun -np P ./matrice_mpi N [complet]
 * (compilée avec -fopenmp uniquement pour omp_get_wtime/cohérence ;
 *  le calcul local n'est PAS parallélisé : produit_lignes(..., 0))
 */
#include "matrice_mpi_commun.h"

int main(int argc, char **argv)
{
    MPI_Init(&argc, &argv);
    int ok = executer_mpi(argc, argv, 0);
    MPI_Finalize();
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}
