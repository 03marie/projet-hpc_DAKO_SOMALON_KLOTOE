# Makefile — Projet HPC 2026-2027 (MPI & OpenMP)
# Toutes les versions sont compilées avec le MÊME niveau d'optimisation (OPT).
#   make            : compile tout dans bin/
#   make clean      : supprime bin/
#   make OPT=-O3    : change le niveau d'optimisation pour toutes les versions

CC     ?= gcc
MPICC  ?= mpicc
OPT    ?= -O2
CFLAGS  = $(OPT) -Wall -Wextra -std=gnu11 -fopenmp
LDLIBS  = -lm

BIN = bin
SEQ_OMP = $(BIN)/ps_seq $(BIN)/matrice_seq $(BIN)/matrice_omp $(BIN)/c1_carres $(BIN)/c2_somme
MPI     = $(BIN)/ps_master_worker $(BIN)/ps_scatterv_reduce $(BIN)/matrice_mpi $(BIN)/matrice_hybride \
          $(BIN)/hello_mpi

all: $(SEQ_OMP) $(MPI)
	@echo "Compilation terminée ($(OPT)) -> $(BIN)/"

$(BIN):
	mkdir -p $(BIN)

# --- Partie A ---
$(BIN)/ps_seq: src/partieA/ps_seq.c src/commun.h | $(BIN)
	$(CC) $(CFLAGS) $< -o $@ $(LDLIBS)
$(BIN)/ps_master_worker: src/partieA/ps_master_worker.c src/commun.h | $(BIN)
	$(MPICC) $(CFLAGS) $< -o $@ $(LDLIBS)
$(BIN)/ps_scatterv_reduce: src/partieA/ps_scatterv_reduce.c src/commun.h | $(BIN)
	$(MPICC) $(CFLAGS) $< -o $@ $(LDLIBS)

# --- Partie B ---
B_H = src/partieB/matrice_commun.h src/commun.h
$(BIN)/matrice_seq: src/partieB/matrice_seq.c $(B_H) | $(BIN)
	$(CC) $(CFLAGS) $< -o $@ $(LDLIBS)
$(BIN)/matrice_omp: src/partieB/matrice_omp.c $(B_H) | $(BIN)
	$(CC) $(CFLAGS) $< -o $@ $(LDLIBS)
$(BIN)/matrice_mpi: src/partieB/matrice_mpi.c src/partieB/matrice_mpi_commun.h $(B_H) | $(BIN)
	$(MPICC) $(CFLAGS) $< -o $@ $(LDLIBS)
$(BIN)/matrice_hybride: src/partieB/matrice_hybride.c src/partieB/matrice_mpi_commun.h $(B_H) | $(BIN)
	$(MPICC) $(CFLAGS) $< -o $@ $(LDLIBS)

# --- Partie C ---
$(BIN)/c1_carres: src/partieC/c1_carres.c src/commun.h | $(BIN)
	$(CC) $(CFLAGS) $< -o $@ $(LDLIBS)
$(BIN)/c2_somme: src/partieC/c2_somme.c src/commun.h | $(BIN)
	$(CC) $(CFLAGS) $< -o $@ $(LDLIBS)

# --- Test du cluster (programme du TP) ---
$(BIN)/hello_mpi: src/hello_mpi.c | $(BIN)
	$(MPICC) $(CFLAGS) $< -o $@

clean:
	rm -rf $(BIN)

.PHONY: all clean
