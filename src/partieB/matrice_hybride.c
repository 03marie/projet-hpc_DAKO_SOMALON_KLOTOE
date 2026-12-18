/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * Partie B.4 — Version hybride MPI + OpenMP.
 * - MPI_Init_thread avec MPI_THREAD_FUNNELED : seul le thread maître de chaque
 *   processus fait des appels MPI ; on VÉRIFIE le niveau effectivement fourni.
 * - Chaque processus calcule ses lignes avec une boucle OpenMP parallèle.
 * - Les appels MPI sont tous hors des régions parallèles.
 *
 * Usage : OMP_NUM_THREADS=2 mpirun -np 2 ./matrice_hybride N [complet]
 */
#include "matrice_mpi_commun.h"

int main(int argc, char **argv)
{
    int fourni;
    MPI_Init_thread(&argc, &argv, MPI_THREAD_FUNNELED, &fourni);
    int rang;
    MPI_Comm_rank(MPI_COMM_WORLD, &rang);
    if (fourni < MPI_THREAD_FUNNELED) {
        if (rang == 0)
            fprintf(stderr, "Erreur : la bibliothèque MPI fournit le niveau %d < MPI_THREAD_FUNNELED (%d)\n",
                    fourni, MPI_THREAD_FUNNELED);
        MPI_Abort(MPI_COMM_WORLD, 2);
    }
    if (rang == 0) {
        const char *noms[] = {"SINGLE", "FUNNELED", "SERIALIZED", "MULTIPLE"};
        printf("[hybride] niveau de thread demandé FUNNELED, fourni %s\n",
               (fourni >= 0 && fourni <= 3) ? noms[fourni] : "?");
    }
    int ok = executer_mpi(argc, argv, 1);
    MPI_Finalize();
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}
