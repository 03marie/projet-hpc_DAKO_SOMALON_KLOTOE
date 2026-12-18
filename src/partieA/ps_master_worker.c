/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * Partie A.2 / A.3 — Produit scalaire, modèle Master/Worker (MPI_Send / MPI_Recv).
 *
 * - Rang 0 = master : possède A et B, envoie à chaque worker sa taille de bloc
 *   puis son bloc de A et de B, et collecte les sommes partielles.
 * - Rangs 1..P-1 = workers : reçoivent leur bloc, calculent la somme partielle
 *   en 64 bits et la renvoient au master.
 *
 * Généralisation (A.3) : nombre quelconque de workers W = P - 1.
 *   Répartition du reste : les (N mod W) premiers workers reçoivent un élément
 *   de plus. Exemple N=10, W=4 -> blocs de 3,3,2,2.
 *
 * Usage : mpirun -np <1+W> ./ps_master_worker N
 * Chronométrage : MPI_Wtime, barrière avant, maximum des temps des rangs.
 *   Le temps inclut la distribution des blocs (communications nécessaires).
 */
#include <stdint.h>
#include <inttypes.h>
#include <mpi.h>
#include "../commun.h"

enum { TAG_TAILLE = 1, TAG_A = 2, TAG_B = 3, TAG_SOMME = 4 };

/* Calcule début et taille du bloc du worker w (0 <= w < nw). */
static void bloc_worker(long n, int nw, int w, long *debut, long *taille)
{
    long base = n / nw, reste = n % nw;
    *taille = base + (w < reste ? 1 : 0);
    *debut  = w * base + (w < reste ? w : reste);
}

int main(int argc, char **argv)
{
    MPI_Init(&argc, &argv);
    int rang, nprocs;
    MPI_Comm_rank(MPI_COMM_WORLD, &rang);
    MPI_Comm_size(MPI_COMM_WORLD, &nprocs);

    if (argc != 2) {
        if (rang == 0) fprintf(stderr, "Usage : mpirun -np <1+W> %s N\n", argv[0]);
        MPI_Finalize();
        return EXIT_FAILURE;
    }
    if (nprocs < 2) {
        if (rang == 0) fprintf(stderr, "Erreur : il faut au moins 2 processus (1 master + 1 worker).\n");
        MPI_Finalize();
        return EXIT_FAILURE;
    }
    long n = lire_entier(argv[1], "N");
    int nw = nprocs - 1;

    int *a = NULL, *b = NULL;
    if (rang == 0) {                       /* Initialisation (hors chrono) */
        a = malloc((size_t)n * sizeof *a);
        b = malloc((size_t)n * sizeof *b);
        if (!a || !b) MPI_Abort(MPI_COMM_WORLD, 1);
        for (long i = 0; i < n; i++) { a[i] = (int)(i + 1); b[i] = 2; }
    }

    MPI_Barrier(MPI_COMM_WORLD);
    double t0 = MPI_Wtime();

    int64_t total = 0, partielle = 0;
    long ma_taille = 0;

    if (rang == 0) {
        /* ---- MASTER : distribution ---- */
        for (int w = 0; w < nw; w++) {
            long debut, taille;
            bloc_worker(n, nw, w, &debut, &taille);
            MPI_Send(&taille, 1, MPI_LONG, w + 1, TAG_TAILLE, MPI_COMM_WORLD);
            if (taille > 0) {
                MPI_Send(a + debut, (int)taille, MPI_INT, w + 1, TAG_A, MPI_COMM_WORLD);
                MPI_Send(b + debut, (int)taille, MPI_INT, w + 1, TAG_B, MPI_COMM_WORLD);
            }
        }
        /* ---- MASTER : collecte (dans n'importe quel ordre) ---- */
        for (int w = 0; w < nw; w++) {
            int64_t s;
            MPI_Recv(&s, 1, MPI_INT64_T, MPI_ANY_SOURCE, TAG_SOMME, MPI_COMM_WORLD, MPI_STATUS_IGNORE);
            total += s;
        }
    } else {
        /* ---- WORKER ---- */
        MPI_Recv(&ma_taille, 1, MPI_LONG, 0, TAG_TAILLE, MPI_COMM_WORLD, MPI_STATUS_IGNORE);
        int *ba = malloc((size_t)(ma_taille > 0 ? ma_taille : 1) * sizeof *ba);
        int *bb = malloc((size_t)(ma_taille > 0 ? ma_taille : 1) * sizeof *bb);
        if (!ba || !bb) MPI_Abort(MPI_COMM_WORLD, 1);
        if (ma_taille > 0) {
            MPI_Recv(ba, (int)ma_taille, MPI_INT, 0, TAG_A, MPI_COMM_WORLD, MPI_STATUS_IGNORE);
            MPI_Recv(bb, (int)ma_taille, MPI_INT, 0, TAG_B, MPI_COMM_WORLD, MPI_STATUS_IGNORE);
        }
        for (long i = 0; i < ma_taille; i++)
            partielle += (int64_t)ba[i] * (int64_t)bb[i];
        MPI_Send(&partielle, 1, MPI_INT64_T, 0, TAG_SOMME, MPI_COMM_WORLD);
        free(ba); free(bb);
    }

    double local = MPI_Wtime() - t0, tmax = 0.0;
    MPI_Reduce(&local, &tmax, 1, MPI_DOUBLE, MPI_MAX, 0, MPI_COMM_WORLD);

    /* Affichages (hors chronométrage) */
    if (rang != 0) {
        char hote[MPI_MAX_PROCESSOR_NAME]; int lh;
        MPI_Get_processor_name(hote, &lh);
        printf("[worker] rang=%d hote=%s taille_bloc=%ld somme_partielle=%" PRId64 "\n",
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
        afficher_resultat("A", "master_worker", n, nprocs, 1, tmax, ok);
        free(a); free(b);
    }
    MPI_Bcast(&ok, 1, MPI_INT, 0, MPI_COMM_WORLD);
    MPI_Finalize();
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}
