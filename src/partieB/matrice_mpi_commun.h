/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * matrice_mpi_commun.h — Corps commun aux versions MPI et hybride MPI+OpenMP.
 *
 * Schéma (tous les rangs, y compris 0, calculent) :
 *   1. MPI_Scatterv : le rang 0 distribue des blocs de lignes de A
 *      (les (N mod P) premiers rangs reçoivent une ligne de plus) ;
 *   2. MPI_Bcast    : B entière est diffusée à tous ;
 *   3. calcul local des lignes de C (séquentiel ou OpenMP selon `hybride`) ;
 *   4. MPI_Gatherv  : le rang 0 rassemble C.
 * Tous les appels MPI sont faits HORS des régions parallèles OpenMP
 * (exigence de MPI_THREAD_FUNNELED pour la version hybride).
 *
 * Chronométrage : barrière, MPI_Wtime, maximum des temps des rangs ;
 * les communications (étapes 1, 2, 4) sont incluses.
 */
#ifndef MATRICE_MPI_COMMUN_H
#define MATRICE_MPI_COMMUN_H

#include <mpi.h>
#include <omp.h>
#include "matrice_commun.h"

static int executer_mpi(int argc, char **argv, int hybride)
{
    int rang, nprocs;
    MPI_Comm_rank(MPI_COMM_WORLD, &rang);
    MPI_Comm_size(MPI_COMM_WORLD, &nprocs);

    int complet;
    long n = lire_args_matrice(argc, argv, &complet);

    /* Répartition des lignes (en nombre d'éléments pour Scatterv/Gatherv) */
    int *counts = malloc((size_t)nprocs * sizeof *counts);
    int *displs = malloc((size_t)nprocs * sizeof *displs);
    long base = n / nprocs, reste = n % nprocs;
    for (int r = 0; r < nprocs; r++) {
        long lignes = base + (r < reste ? 1 : 0);
        long debut  = r * base + (r < reste ? r : reste);
        counts[r] = (int)(lignes * n);
        displs[r] = (int)(debut * n);
    }
    long mes_lignes = counts[rang] / n;

    double *a = NULL, *c = NULL;
    double *b  = malloc((size_t)(n*n) * sizeof *b);
    double *al = malloc((size_t)(mes_lignes > 0 ? mes_lignes*n : 1) * sizeof *al);
    double *cl = malloc((size_t)(mes_lignes > 0 ? mes_lignes*n : 1) * sizeof *cl);
    if (!b || !al || !cl) MPI_Abort(MPI_COMM_WORLD, 1);
    if (rang == 0) {
        a = malloc((size_t)(n*n) * sizeof *a);
        c = malloc((size_t)(n*n) * sizeof *c);
        if (!a || !c) MPI_Abort(MPI_COMM_WORLD, 1);
        init_matrices(a, b, n);                /* initialisation hors chrono */
    }

    int nth = 1;
    if (hybride) {
        #pragma omp parallel
        {
            #pragma omp single
            nth = omp_get_num_threads();
        }
    }

    MPI_Barrier(MPI_COMM_WORLD);
    double t0 = MPI_Wtime();

    MPI_Scatterv(a, counts, displs, MPI_DOUBLE, al, counts[rang], MPI_DOUBLE, 0, MPI_COMM_WORLD);
    MPI_Bcast(b, (int)(n*n), MPI_DOUBLE, 0, MPI_COMM_WORLD);
    produit_lignes(al, b, cl, mes_lignes, n, hybride);   /* aucun appel MPI ici */
    MPI_Gatherv(cl, counts[rang], MPI_DOUBLE, c, counts, displs, MPI_DOUBLE, 0, MPI_COMM_WORLD);

    double local = MPI_Wtime() - t0, tmax = 0.0;
    MPI_Reduce(&local, &tmax, 1, MPI_DOUBLE, MPI_MAX, 0, MPI_COMM_WORLD);

    /* Informations de placement (hors chrono) */
    char hote[MPI_MAX_PROCESSOR_NAME]; int lh;
    MPI_Get_processor_name(hote, &lh);
    if (n <= 8 || nprocs <= 8)
        printf("  rang %d/%d sur %s : %ld lignes, %d thread(s)\n", rang, nprocs, hote, mes_lignes, nth);
    fflush(stdout);
    MPI_Barrier(MPI_COMM_WORLD);

    int ok = 1;
    if (rang == 0) {
        if (n <= 8) afficher_matrice("C", c, n);
        double err;
        ok = verifier(a, b, c, n, complet, &err);
        const char *v = hybride ? "hybride" : "mpi";
        printf("[%s] N=%ld np=%d threads=%d  temps=%.6f s  erreur_max=%.3e  -> %s\n",
               v, n, nprocs, nth, tmax, err, ok ? "OK" : "ERREUR");
        afficher_resultat("B", v, n, nprocs, nth, tmax, ok);
        free(a); free(c);
    }
    free(b); free(al); free(cl); free(counts); free(displs);
    MPI_Bcast(&ok, 1, MPI_INT, 0, MPI_COMM_WORLD);
    return ok;
}

#endif
