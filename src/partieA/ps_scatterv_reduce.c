/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * Partie A.5 — Produit scalaire avec communications collectives :
 *   MPI_Scatterv pour distribuer les blocs, MPI_Reduce pour sommer.
 *
 * Pour rester comparable au modèle Master/Worker, le rang 0 reçoit un bloc
 * VIDE (count = 0) et ne calcule pas : seuls les rangs 1..P-1 travaillent,
 * avec la même répartition du reste que ps_master_worker.c.
 *
 * Usage : mpirun -np <1+W> ./ps_scatterv_reduce N
 */
#include <stdint.h>
#include <inttypes.h>
#include <mpi.h>
#include "../commun.h"

int main(int argc, char **argv)
{
    MPI_Init(&argc, &argv);
    int rang, nprocs;
    MPI_Comm_rank(MPI_COMM_WORLD, &rang);
    MPI_Comm_size(MPI_COMM_WORLD, &nprocs);

    if (argc != 2 || nprocs < 2) {
        if (rang == 0) fprintf(stderr, "Usage : mpirun -np <1+W> %s N   (au moins 2 processus)\n", argv[0]);
        MPI_Finalize();
        return EXIT_FAILURE;
    }
    long n = lire_entier(argv[1], "N");
    int nw = nprocs - 1;

    /* Tableaux counts/displs connus de tous (calcul local, pas de communication) */
    int *counts = malloc((size_t)nprocs * sizeof *counts);
    int *displs = malloc((size_t)nprocs * sizeof *displs);
    long base = n / nw, reste = n % nw;
    counts[0] = 0; displs[0] = 0;
    for (int r = 1; r < nprocs; r++) {
        int w = r - 1;
        counts[r] = (int)(base + (w < reste ? 1 : 0));
        displs[r] = (int)(w * base + (w < reste ? w : reste));
    }

    int *a = NULL, *b = NULL;
    if (rang == 0) {
        a = malloc((size_t)n * sizeof *a);
        b = malloc((size_t)n * sizeof *b);
        if (!a || !b) MPI_Abort(MPI_COMM_WORLD, 1);
        for (long i = 0; i < n; i++) { a[i] = (int)(i + 1); b[i] = 2; }
    }
    int ma_taille = counts[rang];
    int *ba = malloc((size_t)(ma_taille > 0 ? ma_taille : 1) * sizeof *ba);
    int *bb = malloc((size_t)(ma_taille > 0 ? ma_taille : 1) * sizeof *bb);

    MPI_Barrier(MPI_COMM_WORLD);
    double t0 = MPI_Wtime();

    MPI_Scatterv(a, counts, displs, MPI_INT, ba, ma_taille, MPI_INT, 0, MPI_COMM_WORLD);
    MPI_Scatterv(b, counts, displs, MPI_INT, bb, ma_taille, MPI_INT, 0, MPI_COMM_WORLD);

    int64_t partielle = 0, total = 0;
    for (int i = 0; i < ma_taille; i++)
        partielle += (int64_t)ba[i] * (int64_t)bb[i];

    MPI_Reduce(&partielle, &total, 1, MPI_INT64_T, MPI_SUM, 0, MPI_COMM_WORLD);

    double local = MPI_Wtime() - t0, tmax = 0.0;
    MPI_Reduce(&local, &tmax, 1, MPI_DOUBLE, MPI_MAX, 0, MPI_COMM_WORLD);

    if (rang != 0) {
        char hote[MPI_MAX_PROCESSOR_NAME]; int lh;
        MPI_Get_processor_name(hote, &lh);
        printf("[worker] rang=%d hote=%s taille_bloc=%d somme_partielle=%" PRId64 "\n",
               rang, hote, ma_taille, partielle);
        fflush(stdout);
    }
    MPI_Barrier(MPI_COMM_WORLD);

    int ok = 1;
    if (rang == 0) {
        int64_t attendu = (int64_t)n * (int64_t)(n + 1);
        ok = (total == attendu);
        printf("[master] N=%ld workers=%d  S=%" PRId64 "  attendu=%" PRId64 "  -> %s\n",
               n, nw, total, attendu, ok ? "OK" : "ERREUR");
        afficher_resultat("A", "scatterv_reduce", n, nprocs, 1, tmax, ok);
        free(a); free(b);
    }
    free(ba); free(bb); free(counts); free(displs);
    MPI_Bcast(&ok, 1, MPI_INT, 0, MPI_COMM_WORLD);
    MPI_Finalize();
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}
