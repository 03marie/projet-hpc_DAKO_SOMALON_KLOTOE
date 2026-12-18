/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * hello_mpi.c — Programme de test du cluster (TP), enrichi du nom d'hôte
 * et du niveau de thread MPI. Utilisé par scripts/00_verifier_env.sh.
 */
#include <mpi.h>
#include <stdio.h>
#include <omp.h>

int main(int argc, char **argv)
{
    int fourni, rang, taille, lh;
    char hote[MPI_MAX_PROCESSOR_NAME];
    MPI_Init_thread(&argc, &argv, MPI_THREAD_FUNNELED, &fourni);
    MPI_Comm_rank(MPI_COMM_WORLD, &rang);
    MPI_Comm_size(MPI_COMM_WORLD, &taille);
    MPI_Get_processor_name(hote, &lh);
    printf("HELLO rang=%d taille=%d hote=%s omp_threads=%d thread_level=%d\n",
           rang, taille, hote, omp_get_max_threads(), fourni);
    MPI_Finalize();
    return 0;
}
