#!/usr/bin/env bash
# =============================================================================
#  00_verifier_env.sh — Vérification complète de l'environnement du cluster
# -----------------------------------------------------------------------------
#  À lancer SUR LE MASTER, en utilisateur normal (pas root), depuis le dossier
#  du projet placé dans le répertoire partagé NFS (/cluster/...).
#
#  Vérifie, dans l'ordre du TP de création du cluster :
#    1. Contexte local (machine, utilisateur, emplacement du projet)
#    2. Résolution des noms (/etc/hosts) et piège 127.0.1.1
#    3. Outils de compilation (gcc, OpenMP, mpicc, make, python3)
#    4. SSH sans mot de passe (master -> nœuds, nœuds -> master)
#    5. Cohérence des nœuds (architecture, OS, OpenMPI, libgomp, UID, horloge)
#    6. Stockage partagé NFS (montage + fichier visible partout)
#    7. Munge (service + clé identique sur tous les nœuds)
#    8. SLURM (services, états des nœuds, slurm.conf identique, CPUs)
#    9. Réseau (interface du cluster pour OpenMPI, pare-feu)
#   10. Hostfile OpenMPI
#   11. Tests fonctionnels : MPI local, MPI multi-nœuds, srun, (sbatch)
#
#  Usage :  ./scripts/00_verifier_env.sh [--rapide] [--complet]
#     --rapide  : saute les tests fonctionnels (section 11)
#     --complet : ajoute un vrai job sbatch MPI (attend sa fin, ~1 min max)
#  Code retour : 0 si aucun ÉCHEC (des AVERTISSEMENTS sont tolérés), 1 sinon.
#  Le rapport est aussi enregistré dans resultats/env/verification_<date>.log
# =============================================================================
set -u
source "$(dirname "$0")/lib_commun.sh"

RAPIDE=0; COMPLET=0
for a in "$@"; do
    case "$a" in
        --rapide) RAPIDE=1 ;;
        --complet) COMPLET=1 ;;
        -h|--help) sed -n '2,28p' "$0"; exit 0 ;;
        *) echo "Option inconnue : $a"; exit 2 ;;
    esac
done

mkdir -p "${RES}/env"
JOURNAL="${RES}/env/verification_$(horodatage).log"
exec > >(tee -a "${JOURNAL}") 2>&1

NB_OK=0; NB_AVERT=0; NB_ECHEC=0
ECHECS=(); AVERTS=()
ok()    { NB_OK=$((NB_OK+1));       echo "  ${C_VERT}[ OK ]${C_RAZ} $1"; }
avert() { NB_AVERT=$((NB_AVERT+1)); AVERTS+=("$1"); echo "  ${C_JAUNE}[AVERT]${C_RAZ} $1"; [ -n "${2:-}" ] && echo "         → $2"; }
echec() { NB_ECHEC=$((NB_ECHEC+1)); ECHECS+=("$1"); echo "  ${C_ROUGE}[ÉCHEC]${C_RAZ} $1"; [ -n "${2:-}" ] && echo "         → $2"; }
present() { command -v "$1" >/dev/null 2>&1; }

SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new)
# rssh <hote> <commande> : commande distante non interactive, 20 s max
# -n : ssh ne lit pas l'entrée standard (sinon il « avale » les lignes des boucles while read)
rssh() { local h="$1"; shift; timeout 20 ssh -n "${SSH_OPTS[@]}" "$h" "$@" 2>/dev/null; }

# Les nœuds joignables en SSH (remplie en section 4)
NOEUDS_OK=()

echo "${C_GRAS}Vérification de l'environnement — $(date '+%F %T')${C_RAZ}"
echo "Projet : ${RACINE}"
echo "Master attendu : ${MASTER} | Nœuds de calcul : ${NOEUDS_CALCUL}"

# -----------------------------------------------------------------------------
titre "1. Contexte local"
HOTE="$(hostname -s)"
if [ "${HOTE}" = "${MASTER}" ]; then ok "script lancé sur le master (${HOTE})"
else avert "script lancé sur « ${HOTE} » et non sur « ${MASTER} »" "lancez-le depuis le master, ou corrigez MASTER dans config.sh"; fi

if [ "$(id -u)" = 0 ]; then
    avert "exécution en root" "OpenMPI refuse root par défaut ; travaillez avec votre compte utilisateur (sudo seulement pour l'administration)"
else ok "utilisateur non root : $(id -un) (uid $(id -u))"; fi

case "${RACINE}/" in
    "${REPERTOIRE_PARTAGE}"/*) ok "projet situé dans le partage NFS (${REPERTOIRE_PARTAGE})" ;;
    *) echec "le projet n'est PAS dans ${REPERTOIRE_PARTAGE} (actuellement ${RACINE})" \
             "copiez le dossier : cp -r $(basename "${RACINE}") ${REPERTOIRE_PARTAGE}/ ; les nœuds doivent voir les mêmes binaires au même chemin" ;;
esac

if touch "${RACINE}/.test_ecriture" 2>/dev/null; then ok "dossier du projet accessible en écriture"; rm -f "${RACINE}/.test_ecriture"
else echec "impossible d'écrire dans ${RACINE}" "sudo chown -R $(id -un): ${RACINE}"; fi

info "CPU : $(LC_ALL=C lscpu 2>/dev/null | awk -F: '/Model name/ {gsub(/^ +/,"",$2); print $2; exit}') | cœurs : $(nproc) | RAM : $(free -h | awk '/Mem:/ {print $2}')"

# -----------------------------------------------------------------------------
titre "2. Résolution des noms"
for h in ${MASTER} ${NOEUDS_CALCUL}; do
    ip="$(getent ahostsv4 "$h" | awk '{print $1; exit}')"
    if [ -z "${ip}" ]; then
        echec "« $h » ne se résout pas" "ajoutez « <IP> $h » dans /etc/hosts sur TOUS les nœuds"
    elif [[ "${ip}" == 127.* ]]; then
        echec "« $h » se résout en ${ip} (boucle locale)" \
              "dans /etc/hosts, supprimez/commentez la ligne « 127.0.1.1 $h » : SLURM et OpenMPI annonceraient une adresse injoignable"
    else ok "$h → ${ip}"; fi
done
IP_MASTER="$(getent ahostsv4 "${MASTER}" | awk '{print $1; exit}')"

# -----------------------------------------------------------------------------
titre "3. Outils de compilation (master)"
for outil in gcc make mpicc mpirun; do
    if present "$outil"; then ok "$outil : $(command -v "$outil")"
    else echec "$outil introuvable" "sudo apt install build-essential openmpi-bin libopenmpi-dev"; fi
done
present gcc && info "$(gcc --version | head -1)"
present mpirun && info "$(mpirun --version 2>/dev/null | head -1)"

TMPD="$(mktemp -d)"; trap 'rm -rf "${TMPD}"' EXIT
cat > "${TMPD}/omp.c" <<'EOF'
#include <omp.h>
#include <stdio.h>
int main(void){ int n=0;
#pragma omp parallel
{
#pragma omp single
 n = omp_get_num_threads(); }
 printf("%d\n", n); return 0; }
EOF
if present gcc && gcc -fopenmp "${TMPD}/omp.c" -o "${TMPD}/omp" 2>/dev/null; then
    n="$(OMP_NUM_THREADS=2 "${TMPD}/omp")"
    if [ "$n" = 2 ]; then ok "OpenMP fonctionne (gcc -fopenmp, 2 threads obtenus)"
    else echec "OpenMP compile mais donne $n thread(s) au lieu de 2"; fi
else echec "compilation OpenMP impossible (gcc -fopenmp)" "sudo apt install build-essential"; fi

if present mpicc; then
    comp="$(mpicc --showme:command 2>/dev/null || echo '?')"
    if [ "${comp}" = gcc ] || [ "${comp}" = "?" ]; then ok "mpicc utilise ${comp}"
    else avert "mpicc utilise « ${comp} » et non gcc" "les versions séquentielles et MPI doivent utiliser le même compilateur"; fi
fi

if present python3; then
    ok "python3 : $(python3 --version 2>&1)"
    if python3 -c "import matplotlib" 2>/dev/null; then ok "matplotlib disponible (courbes)"
    else avert "matplotlib absent : les courbes ne seront pas générées" "sudo apt install python3-matplotlib"; fi
else avert "python3 absent : l'analyse automatique (07_analyser.py) ne pourra pas tourner" "sudo apt install python3 python3-matplotlib"; fi

# -----------------------------------------------------------------------------
titre "4. SSH sans mot de passe"
for h in ${NOEUDS_CALCUL}; do
    if rssh "$h" true; then ok "${MASTER} → $h"; NOEUDS_OK+=("$h")
    else echec "${MASTER} → $h : connexion SSH sans mot de passe impossible" \
               "ssh-copy-id $h  (puis testez : ssh $h hostname)"; fi
done
if rssh "${MASTER}" true; then ok "${MASTER} → ${MASTER} (nécessaire si le master figure dans le hostfile)"
else avert "${MASTER} → ${MASTER} impossible sans mot de passe" "ssh-copy-id ${MASTER}"; fi
for h in "${NOEUDS_OK[@]}"; do
    if rssh "$h" "ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new ${MASTER} true"; then ok "$h → ${MASTER}"
    else avert "$h → ${MASTER} sans mot de passe impossible" \
               "non bloquant (MPI est lancé depuis le master) ; l'option plm_rsh_no_tree_spawn de config.sh évite les ssh nœud→nœud"; fi
done

# -----------------------------------------------------------------------------
titre "5. Cohérence des nœuds"
ARCH="$(uname -m)"; OS="$(. /etc/os-release && echo "${PRETTY_NAME}")"
MPIV="$(mpirun --version 2>/dev/null | head -1)"; MON_UID="$(id -u)"
info "référence (master) : ${ARCH} | ${OS} | ${MPIV}"
for h in "${NOEUDS_OK[@]}"; do
    r="$(rssh "$h" 'uname -m; . /etc/os-release; echo "$PRETTY_NAME"; mpirun --version 2>/dev/null | head -1; id -u; nproc; date +%s; ldconfig -p | grep -c libgomp')"
    mapfile -t v <<< "$r"
    [ "${v[0]:-}" = "${ARCH}" ] && ok "$h : architecture ${ARCH}" || echec "$h : architecture « ${v[0]:-?} » ≠ ${ARCH}"
    [ "${v[1]:-}" = "${OS}" ] && ok "$h : même OS" || avert "$h : OS « ${v[1]:-?} » ≠ « ${OS} »" "les binaires compilés sur le master peuvent ne pas fonctionner"
    if [ -z "${v[2]:-}" ]; then echec "$h : OpenMPI absent" "sur $h : sudo apt install openmpi-bin openmpi-common libopenmpi-dev"
    elif [ "${v[2]}" = "${MPIV}" ]; then ok "$h : même version OpenMPI"
    else echec "$h : « ${v[2]} » ≠ « ${MPIV} »" "installez la même version d'OpenMPI partout"; fi
    [ "${v[3]:-}" = "${MON_UID}" ] && ok "$h : même UID (${MON_UID})" \
        || echec "$h : UID ${v[3]:-?} ≠ ${MON_UID}" "créez l'utilisateur avec le même UID sur tous les nœuds (droits NFS et SLURM en dépendent)"
    [ "${v[6]:-0}" -gt 0 ] 2>/dev/null && ok "$h : libgomp (runtime OpenMP) présente" \
        || echec "$h : libgomp absente" "sur $h : sudo apt install libgomp1"
    if [ -n "${v[5]:-}" ]; then
        d=$(( $(date +%s) - v[5] )); d=${d#-}
        if [ "$d" -le 5 ]; then ok "$h : horloge synchronisée (écart ${d}s)"
        elif [ "$d" -le 120 ]; then avert "$h : écart d'horloge ${d}s" "sudo timedatectl set-ntp true sur tous les nœuds"
        else echec "$h : écart d'horloge ${d}s (Munge refusera les jetons)" "sudo timedatectl set-ntp true (ou réglez l'heure)"; fi
    fi
    info "$h : ${v[4]:-?} cœur(s)"
done

# -----------------------------------------------------------------------------
titre "6. Stockage partagé NFS (${REPERTOIRE_PARTAGE})"
if mountpoint -q "${REPERTOIRE_PARTAGE}" 2>/dev/null; then
    info "${REPERTOIRE_PARTAGE} est un point de montage sur le master"
elif [ -d "${REPERTOIRE_PARTAGE}" ]; then ok "${REPERTOIRE_PARTAGE} existe sur le master (répertoire exporté)"
else echec "${REPERTOIRE_PARTAGE} n'existe pas sur le master" "voir Étape 3 du TP (NFS)"; fi
if present showmount; then
    if showmount -e localhost 2>/dev/null | grep -q "^${REPERTOIRE_PARTAGE}"; then ok "export NFS actif : $(showmount -e localhost 2>/dev/null | grep "^${REPERTOIRE_PARTAGE}")"
    else avert "showmount ne liste pas ${REPERTOIRE_PARTAGE}" "vérifiez /etc/exports puis : sudo exportfs -ra && sudo systemctl restart nfs-kernel-server"; fi
fi
JETON="verif_$$_$(date +%s)"
if echo "${JETON}" > "${RACINE}/.nfs_test" 2>/dev/null; then
    for h in "${NOEUDS_OK[@]}"; do
        if ! rssh "$h" "mountpoint -q ${REPERTOIRE_PARTAGE}"; then
            echec "$h : ${REPERTOIRE_PARTAGE} n'est pas monté" \
                  "sur $h : sudo mount ${MASTER}:${REPERTOIRE_PARTAGE} ${REPERTOIRE_PARTAGE} ; pour le rendre permanent, ajoutez dans /etc/fstab : ${MASTER}:${REPERTOIRE_PARTAGE} ${REPERTOIRE_PARTAGE} nfs defaults,_netdev 0 0"
            continue
        fi
        if [ "$(rssh "$h" "cat '${RACINE}/.nfs_test'")" = "${JETON}" ]; then ok "$h : voit le projet et le fichier test (NFS OK)"
        else echec "$h : ne voit pas ${RACINE}/.nfs_test" "le projet doit être dans ${REPERTOIRE_PARTAGE} et le montage à jour"; fi
        if rssh "$h" "touch '${RACINE}/.nfs_test_$h' && rm -f '${RACINE}/.nfs_test_$h'"; then ok "$h : écriture possible dans le projet"
        else avert "$h : écriture impossible dans le projet" "nécessaire pour les sorties SLURM : vérifiez rw dans /etc/exports et les droits"; fi
    done
    rm -f "${RACINE}/.nfs_test"
fi

# -----------------------------------------------------------------------------
titre "7. Munge (authentification SLURM)"
if present munge && present unmunge; then
    systemctl is-active --quiet munge && ok "munge actif sur ${MASTER}" \
        || echec "munge inactif sur ${MASTER}" "sudo systemctl enable --now munge ; journalctl -u munge"
    munge -n 2>/dev/null | unmunge >/dev/null 2>&1 && ok "munge -n | unmunge (local) OK" || echec "jeton munge local invalide"
    for h in "${NOEUDS_OK[@]}"; do
        rssh "$h" "systemctl is-active --quiet munge" && ok "munge actif sur $h" \
            || echec "munge inactif sur $h" "sur $h : sudo systemctl enable --now munge"
        if munge -n 2>/dev/null | timeout 20 ssh "${SSH_OPTS[@]}" "$h" unmunge >/dev/null 2>&1; then
            ok "jeton du master décodé par $h (clé munge identique)"
        else echec "$h ne décode pas les jetons du master (clé différente ou horloge)" \
                   "recopiez /etc/munge/munge.key, puis sur $h : sudo chown munge:munge /etc/munge/munge.key && sudo chmod 400 /etc/munge/munge.key && sudo systemctl restart munge"; fi
    done
else echec "munge non installé" "sudo apt install munge libmunge-dev (tous les nœuds)"; fi

# -----------------------------------------------------------------------------
titre "8. SLURM"
SLURM_OK=1
for c in sinfo squeue srun sbatch scontrol; do
    present "$c" || { echec "commande $c absente" "sudo apt install slurm-wlm"; SLURM_OK=0; }
done
if [ "${SLURM_OK}" = 1 ]; then
    ok "commandes SLURM présentes ($(sinfo --version 2>/dev/null))"
    systemctl is-active --quiet slurmctld && ok "slurmctld actif sur ${MASTER}" \
        || echec "slurmctld inactif" "sudo systemctl restart slurmctld ; diagnostic : sudo journalctl -u slurmctld -n 50 ou sudo slurmctld -D -vvv"
    for h in "${NOEUDS_OK[@]}"; do
        rssh "$h" "systemctl is-active --quiet slurmd" && ok "slurmd actif sur $h" \
            || echec "slurmd inactif sur $h" "sur $h : sudo systemctl restart slurmd ; diagnostic : sudo slurmd -D -vvv"
    done

    if timeout 15 scontrol ping >/dev/null 2>&1; then ok "contrôleur joignable (scontrol ping)"
    else echec "scontrol ping échoue" "vérifiez SlurmctldHost/ControlMachine=${MASTER} dans slurm.conf et le service slurmctld"; fi

    # États des nœuds
    while read -r nom etat cpus; do
        [ -z "${nom}" ] && continue
        case "${etat}" in
            idle*|mix*|alloc*|comp*) ok "nœud ${nom} : ${etat} (${cpus} CPU déclarés)" ;;
            down*|drain*|fail*|unk*|not_resp*|*'*')
                echec "nœud ${nom} : état ${etat}" \
                      "raison : scontrol show node ${nom} | grep Reason ; puis : sudo scontrol update nodename=${nom} state=resume" ;;
            *) avert "nœud ${nom} : état ${etat}" ;;
        esac
    done < <(timeout 15 sinfo -N -h -o "%N %t %c" 2>/dev/null | sort -u)

    # CPUs déclarés vs réels
    for h in "${NOEUDS_OK[@]}"; do
        decl="$(timeout 15 scontrol show node "$h" 2>/dev/null | grep -o 'CPUTot=[0-9]*' | cut -d= -f2)"
        reel="$(rssh "$h" nproc)"
        if [ -n "${decl}" ] && [ -n "${reel}" ]; then
            if [ "${decl}" -le "${reel}" ]; then ok "$h : CPUs=${decl} déclarés ≤ ${reel} réels"
            else echec "$h : CPUs=${decl} déclarés > ${reel} réels" "corrigez NodeName=... CPUs=${reel} dans slurm.conf (sur tous les nœuds) puis redémarrez slurmctld/slurmd"; fi
        fi
    done

    # slurm.conf identique partout
    CONF="$(timeout 15 scontrol show config 2>/dev/null | awk -F'= ' '/^SLURM_CONF/ {print $2}')"
    CONF="${CONF:-/etc/slurm/slurm.conf}"
    if [ -r "${CONF}" ]; then
        ref="$(md5sum < "${CONF}" | cut -d' ' -f1)"
        for h in "${NOEUDS_OK[@]}"; do
            s="$(rssh "$h" "md5sum < ${CONF}" | cut -d' ' -f1)"
            [ "$s" = "$ref" ] && ok "$h : ${CONF} identique au master" \
                || echec "$h : ${CONF} différent du master" "scp ${CONF} $h:/tmp/ puis sur $h : sudo mv /tmp/slurm.conf ${CONF} && sudo systemctl restart slurmd"
        done
        grep -Eq '^[[:space:]]*MpiDefault[[:space:]]*=[[:space:]]*(mpi/)?openmpi' "${CONF}" && \
            avert "slurm.conf contient MpiDefault=mpi/openmpi (plugin retiré des versions récentes de SLURM)" \
                  "remplacez par MpiDefault=none (ou pmix) si srun/slurmctld se plaignent ; mpirun dans sbatch fonctionne avec OpenMPI"
        grep -Eq '^[[:space:]]*ControlMachine' "${CONF}" && \
            info "ControlMachine est obsolète (accepté) ; l'équivalent moderne est SlurmctldHost=${MASTER}"
    else avert "${CONF} illisible" "vérifiez le chemin de slurm.conf"; fi

    PART="$(timeout 15 sinfo -h -o '%P %a' 2>/dev/null | head -1)"
    [ -n "${PART}" ] && ok "partition : ${PART}" || echec "aucune partition SLURM visible"
fi

# -----------------------------------------------------------------------------
titre "9. Réseau et pare-feu"
if [ -n "${IP_MASTER}" ] && present ip; then
    IFACE="$(ip -o -4 addr show | awk -v ip="${IP_MASTER}" '{split($4,a,"/"); if (a[1]==ip) print $2}')"
    NB_IF="$(ip -o -4 addr show | awk '$2!="lo"' | wc -l)"
    if [ -n "${IFACE}" ]; then
        ok "l'IP du master (${IP_MASTER}) est portée par l'interface ${IFACE}"
        if [ -z "${MPI_IFACE}" ] && [ "${NB_IF}" -gt 1 ]; then
            avert "${NB_IF} interfaces réseau actives et MPI_IFACE vide" \
                  "mettez MPI_IFACE=\"${IFACE}\" dans config.sh (évite que mpirun se bloque sur l'interface NAT)"
        elif [ -n "${MPI_IFACE}" ] && [ "${MPI_IFACE}" != "${IFACE}" ]; then
            echec "MPI_IFACE=${MPI_IFACE} mais l'IP du cluster est sur ${IFACE}" "corrigez MPI_IFACE dans config.sh"
        elif [ -n "${MPI_IFACE}" ]; then ok "MPI_IFACE=${MPI_IFACE} cohérent"; fi
    else
        avert "l'IP ${IP_MASTER} de « ${MASTER} » n'est portée par aucune interface locale" "êtes-vous bien sur le master ? /etc/hosts est-il juste ?"
    fi
fi
for h in "${MASTER}" "${NOEUDS_OK[@]}"; do
    # « systemctl is-active ufw » répond active même pare-feu désactivé : on lit ufw.conf
    TEST_UFW="grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf && echo active"
    if [ "$h" = "${MASTER}" ]; then st="$(bash -c "${TEST_UFW}")"; else st="$(rssh "$h" "${TEST_UFW}")"; fi
    if [ "${st}" = active ]; then
        avert "$h : pare-feu ufw actif" "MPI et SLURM utilisent des ports dynamiques : autorisez le réseau du cluster (sudo ufw allow from <réseau>/24) ou désactivez ufw en TP"
    else ok "$h : ufw inactif"; fi
done

# -----------------------------------------------------------------------------
titre "10. Hostfile OpenMPI (${HOSTFILE})"
if [ -f "${HOSTFILE}" ]; then
    while read -r h reste; do
        slots="$(echo "${reste}" | grep -o 'slots=[0-9]*' | cut -d= -f2)"; slots="${slots:-1}"
        case "$h" in
            "${MASTER}"|localhost|"${HOTE}") reel="$(nproc)" ;;
            *) reel="$(rssh "$h" nproc)" ;;
        esac
        if [ -z "${reel}" ]; then echec "hostfile : $h injoignable" "vérifiez /etc/hosts et ssh $h"
        elif [ "${slots}" -le "${reel}" ]; then ok "hostfile : $h slots=${slots} (≤ ${reel} cœurs)"
        else avert "hostfile : $h slots=${slots} > ${reel} cœurs réels" "réduisez slots à ${reel} pour des mesures honnêtes"; fi
    done < <(grep -Ev '^[[:space:]]*(#|$)' "${HOSTFILE}")
    info "slots totaux (exécution directe) : $(MODE_EXEC=direct slots_disponibles)"
else echec "hostfile ${HOSTFILE} absent" "créez-le (voir modèle « hosts » du projet)"; fi

# -----------------------------------------------------------------------------
if [ "${RAPIDE}" = 0 ]; then
    titre "11. Tests fonctionnels"
    if present mpicc && mkdir -p "${BIN}" && mpicc -O2 -fopenmp "${RACINE}/src/hello_mpi.c" -o "${BIN}/hello_mpi" 2>"${TMPD}/cc.log"; then
        ok "hello_mpi compilé dans bin/"
        # a) MPI local
        construire_mpirun 2
        # même commande, sans « --hostfile <fichier> » pour rester local
        loc=(); sauter=0
        for x in "${MPIRUN[@]}"; do
            if [ "${sauter}" = 1 ]; then sauter=0; continue; fi
            if [ "$x" = --hostfile ]; then sauter=1; continue; fi
            loc+=("$x")
        done
        # 2 processus sur une machine qui peut n'avoir qu'1 cœur : autoriser la surcharge
        [[ " ${loc[*]} " == *" --oversubscribe "* ]] || loc+=(--oversubscribe)
        if out="$(OMP_NUM_THREADS=1 timeout 60 "${loc[@]}" "${BIN}/hello_mpi" 2>&1)" && [ "$(echo "$out" | grep -c '^HELLO')" = 2 ]; then
            ok "MPI local : 2 processus sur ${HOTE}"
            echo "$out" | grep -q 'thread_level=[123]' && ok "MPI_THREAD_FUNNELED disponible (requis pour la version hybride)" \
                || echec "niveau MPI_THREAD_FUNNELED non fourni"
        else echec "MPI local échoue" "sortie : $(echo "$out" | tail -3 | tr '\n' ' ')"; fi

        # b) MPI multi-nœuds via hostfile
        if [ -f "${HOSTFILE}" ]; then
            nb_hotes="$(grep -Ev '^[[:space:]]*(#|$)' "${HOSTFILE}" | wc -l)"
            MODE_EXEC=direct construire_mpirun "${nb_hotes}"
            info "commande : ${MPIRUN[*]} bin/hello_mpi"
            if out="$(OMP_NUM_THREADS=1 timeout 60 "${MPIRUN[@]}" "${BIN}/hello_mpi" 2>&1)"; then
                vus="$(echo "$out" | grep '^HELLO' | grep -o 'hote=[^ ]*' | sort -u | wc -l)"
                if [ "${vus}" = "${nb_hotes}" ]; then ok "MPI multi-nœuds : ${vus} machines différentes répondent ($(echo "$out" | grep -o 'hote=[^ ]*' | cut -d= -f2 | sort -u | tr '\n' ' '))"
                else echec "MPI multi-nœuds : ${vus} machine(s) distincte(s) au lieu de ${nb_hotes}" "$(echo "$out" | tail -3 | tr '\n' ' ')"; fi
            else
                code=$?
                if [ $code = 124 ]; then echec "MPI multi-nœuds bloqué (timeout 60 s)" "cause classique : mauvaise interface réseau → réglez MPI_IFACE dans config.sh (section 9) ; ou pare-feu"
                else echec "MPI multi-nœuds échoue" "$(echo "$out" | tail -4 | tr '\n' ' ')"; fi
            fi
        fi
    else echec "compilation de hello_mpi impossible" "$(tail -3 "${TMPD}/cc.log" 2>/dev/null | tr '\n' ' ')"; fi

    # c) srun
    if [ "${SLURM_OK}" = 1 ]; then
        nbn="${SLURM_NOEUDS}"
        if out="$(timeout 60 srun -N "${nbn}" -n "${nbn}" hostname 2>&1)"; then
            ok "srun -N ${nbn} hostname : $(echo "$out" | sort -u | tr '\n' ' ')"
        else echec "srun échoue ou attend des ressources" "$(echo "$out" | tail -2 | tr '\n' ' ') ; vérifiez sinfo / squeue"; fi
    fi

    # d) vrai job sbatch MPI (option --complet)
    if [ "${COMPLET}" = 1 ] && [ "${SLURM_OK}" = 1 ] && [ -x "${BIN}/hello_mpi" ]; then
        mkdir -p "${RES}/slurm"
        info "soumission d'un job sbatch MPI de test (attente de la fin)…"
        sortie_job="${RES}/slurm/verif_hello_%j.out"
        job_test="${RES}/slurm/verif_hello.sbatch"
        cat > "${job_test}" <<EOJ
#!/bin/bash
#SBATCH --job-name=verif_hello
#SBATCH --nodes=${SLURM_NOEUDS}
#SBATCH --ntasks=${SLURM_TACHES}
#SBATCH --time=00:02:00
#SBATCH --output=${sortie_job}
cd "${RACINE}" || exit 1
source scripts/lib_commun.sh
construire_mpirun ${SLURM_TACHES}
echo "commande : \${MPIRUN[*]} ${BIN}/hello_mpi"
OMP_NUM_THREADS=1 "\${MPIRUN[@]}" "${BIN}/hello_mpi"
EOJ
        jid="$(cd "${RACINE}" && timeout 120 sbatch --parsable --wait "${job_test}" 2>&1)"
        f="${RES}/slurm/verif_hello_${jid##*$'\n'}.out"
        if [ -f "$f" ] && [ "$(grep -c '^HELLO' "$f")" = "${SLURM_TACHES}" ]; then ok "job sbatch MPI : ${SLURM_TACHES} processus ($(grep -o 'hote=[^ ]*' "$f" | cut -d= -f2 | sort | uniq -c | tr '\n' ' '))"
        else echec "job sbatch MPI en échec" "voir ${f:-resultats/slurm/} ; sacct -j ${jid##*$'\n'}"; fi
    fi
fi

# -----------------------------------------------------------------------------
titre "Bilan"
echo "  ${C_VERT}${NB_OK} OK${C_RAZ} | ${C_JAUNE}${NB_AVERT} avertissement(s)${C_RAZ} | ${C_ROUGE}${NB_ECHEC} échec(s)${C_RAZ}"
if [ "${NB_ECHEC}" -gt 0 ]; then
    echo "  ${C_ROUGE}À corriger avant de continuer :${C_RAZ}"
    for e in "${ECHECS[@]}"; do echo "    - $e"; done
fi
if [ "${NB_AVERT}" -gt 0 ]; then
    echo "  ${C_JAUNE}À examiner :${C_RAZ}"
    for e in "${AVERTS[@]}"; do echo "    - $e"; done
fi
echo "  Rapport enregistré : ${JOURNAL}"
if [ "${NB_ECHEC}" -eq 0 ]; then echo "  ${C_VERT}${C_GRAS}Environnement prêt. Étape suivante : ./scripts/01_compiler.sh${C_RAZ}"; exit 0
else exit 1; fi
