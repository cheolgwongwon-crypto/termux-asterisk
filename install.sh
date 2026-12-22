#!/usr/bin/env bash
# termux-asterisk — install.sh
# ---------------------------------------------------------------------------
# Android Termux (proot-distro Ubuntu 24.04 LTS) 안에 로컬 Asterisk SIP 서버를 설치합니다.
# - 루트(root) 불필요
# - 외부 SIP 트렁크 불필요 (같은 Wi-Fi의 Linphone끼리 통화 테스트용)
# - 재실행해도 기존 내선 비밀번호와 계정을 유지합니다.
#
# 참고: Debian 12(Bookworm)와 13(Trixie)은 asterisk 패키지를 제거했습니다.
#       Ubuntu 24.04 LTS(noble)는 universe 저장소에 asterisk(1:20.6.0)를 제공하므로
#       Ubuntu 24.04 컨테이너를 사용합니다.
# ---------------------------------------------------------------------------

set -euo pipefail

REPO_URL="https://github.com/cheolgwongwon-crypto/termux-asterisk"
DISTRO_NAME="ubuntu"

say()  { printf '\033[1;36m[termux-asterisk]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[termux-asterisk]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[termux-asterisk] 오류:\033[0m %s\n' "$*" >&2; exit 1; }

# --- 1. Termux 환경 확인 ---------------------------------------------------
if ! command -v pkg >/dev/null 2>&1; then
  die "이 스크립트는 Android Termux 앱에서 실행해야 합니다. Termux를 열고 다시 실행해 주세요."
fi

# Termux 접두사 경로 (보통 자동으로 설정되어 있습니다)
: "${PREFIX:=/data/data/com.termux/files/usr}"
export PREFIX

# --- 2. proot-distro 설치 (없을 때만) --------------------------------------
if ! command -v proot-distro >/dev/null 2>&1; then
  say "proot-distro를 설치합니다: pkg install -y proot-distro"
  pkg install -y proot-distro
else
  say "proot-distro가 이미 설치되어 있습니다."
fi
command -v proot-distro >/dev/null 2>&1 || die "proot-distro 설치에 실패했습니다."

# --- 3. proot-distro 버전에 따라 Ubuntu 설치 이름 결정 ---------------------
# v5 이상: OCI 태그(ubuntu:24.04)를 사용합니다.
# v4 이하: 레거시 별칭(ubuntu)을 사용합니다.
detect_proot_distro_major() {
  local out major=""
  # v4·v5 모두 `--help` 출력 끝에 버전이 들어 있습니다.
  #  v5: "PRoot-Distro version '5.12.0' by ..."
  #  v4: "Proot-Distro v4.38.0 by Termux ..."
  out="$(proot-distro --help 2>&1 || true)"
  major="$(printf '%s\n' "$out" | grep -oiE "(version[^0-9]{0,8}|proot-distro v)[0-9]+" | grep -oE '[0-9]+' | head -n 1 || true)"
  # 그래도 못 찾으면 `--version` 출력으로 한 번 더 시도합니다.
  if [ -z "$major" ]; then
    out="$(proot-distro --version 2>&1 || true)"
    major="$(printf '%s\n' "$out" | grep -oiE "(version[^0-9]{0,8}|proot-distro v)[0-9]+" | grep -oE '[0-9]+' | head -n 1 || true)"
    if [ -z "$major" ]; then
      major="$(printf '%s\n' "$out" | grep -oE '[0-9]+' | head -n 1 || true)"
    fi
  fi
  printf '%s' "${major:-0}"
}

PD_MAJOR="$(detect_proot_distro_major)"
if [ "${PD_MAJOR:-0}" -ge 5 ] 2>/dev/null; then
  DISTRO_IMAGE="ubuntu:24.04"
else
  DISTRO_IMAGE="ubuntu"
fi
say "proot-distro 버전: ${PD_MAJOR:-알 수 없음} → Ubuntu 설치 대상: ${DISTRO_IMAGE}"

# 이미 설치된 Ubuntu 컨테이너가 있는지 확인
# v5: containers/<name>/rootfs (OCI 태그 'ubuntu:24.04'로 설치해도 컨테이너 이름은 'ubuntu'),
# v4: installed-rootfs/<name>
is_ubuntu_installed() {
  [ -d "$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs" ] && return 0
  [ -d "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu" ] && return 0
  return 1
}

if is_ubuntu_installed; then
  say "Ubuntu proot 컨테이너가 이미 설치되어 있습니다. 그대로 재사용합니다."
else
  say "Ubuntu(${DISTRO_IMAGE})을 proot-distro에 설치합니다. 처음에는 몇 분 걸릴 수 있습니다..."
  if ! proot-distro install "$DISTRO_IMAGE"; then
    if [ "$DISTRO_IMAGE" = "ubuntu:24.04" ]; then
      warn "ubuntu:24.04 설치 실패 — 레거시 이름 'ubuntu'으로 다시 시도합니다."
      proot-distro install ubuntu || die "Ubuntu proot-distro 설치에 실패했습니다."
    else
      die "Ubuntu proot-distro 설치에 실패했습니다."
    fi
  fi
fi

# --- 4. 서버 Wi-Fi IP 알아내기 (가능하면) ----------------------------------
detect_wifi_ip() {
  local ip=""
  if command -v ip >/dev/null 2>&1; then
    ip="$(ip -4 -o addr show wlan0 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n 1 || true)"
  fi
  if [ -z "$ip" ] && command -v ifconfig >/dev/null 2>&1; then
    ip="$(ifconfig wlan0 2>/dev/null | awk '/inet /{print $2}' | head -n 1 || true)"
  fi
  printf '%s' "$ip"
}
WIFI_IP="$(detect_wifi_ip)"

# --- 5. Ubuntu 안에서 Asterisk 설치 + 설정 --------------------------------
say "Ubuntu 안에서 Asterisk 설치와 설정을 진행합니다 (처음에는 몇 분 걸릴 수 있습니다)..."
proot-distro login "$DISTRO_NAME" -- bash -s -- "${WIFI_IP}" <<'UBUNTU_SETUP'
set -eu

WIFI_IP="${1:-}"

export DEBIAN_FRONTEND=noninteractive

# --- apt 저장소에 universe 컴포넌트 활성화 ---------------------------------
# Ubuntu 24.04 LTS의 asterisk(1:20.6.0)는 universe 저장소에 있습니다.
# Ubuntu 24.04 기본 설정(/etc/apt/sources.list.d/ubuntu.sources)에는 보통
# 'main restricted universe multiverse'가 모두 들어 있지만, 빠져 있으면 추가합니다.
has_universe_component() {
  local f out=""
  for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
    [ -f "$f" ] || continue
    out="$(sed 's/#.*$//' "$f" | grep -E '(^|[[:space:]])universe([[:space:]]|$)' || true)"
    if [ -n "$out" ]; then
      return 0
    fi
  done
  return 1
}

enable_universe_component() {
  local f
  if has_universe_component; then
    echo "[ubuntu] apt 저장소에 universe 컴포넌트가 이미 활성화되어 있습니다."
    return 0
  fi

  echo "[ubuntu] apt 저장소에 universe 컴포넌트를 추가합니다..."
  for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
    [ -f "$f" ] || continue
    # deb822 형식 (Ubuntu 24.04 기본 ubuntu.sources): Components: main restricted ...
    if grep -qE '^[[:space:]]*Components:' "$f"; then
      cp -a "$f" "$f.before-universe" 2>/dev/null || true
      sed -i -E '/^[[:space:]]*Components:/{ /(^|[[:space:]])universe([[:space:]]|$)/! s/[[:space:]]*$/ universe/ }' "$f"
    fi
    # 전통 형식 sources.list: deb http://... noble main restricted
    if grep -qE '^[[:space:]]*deb(-src)?[[:space:]]' "$f"; then
      cp -a "$f" "$f.before-universe" 2>/dev/null || true
      sed -i -E '/^[[:space:]]*deb(-src)?[[:space:]]/{ /(^|[[:space:]])universe([[:space:]]|$)/! s/[[:space:]]*$/ universe/ }' "$f"
    fi
  done

  # 위 편집으로 universe가 생기지 않았으면 우분투 기본 저장소 한 줄을 추가합니다.
  if ! has_universe_component; then
    local mirror="http://ports.ubuntu.com/ubuntu-ports"
    case "$(dpkg --print-architecture 2>/dev/null || uname -m)" in
      amd64|x86_64) mirror="http://archive.ubuntu.com/ubuntu" ;;
    esac
    local codename="noble"
    if [ -r /etc/os-release ]; then
      codename="$(. /etc/os-release 2>/dev/null; printf '%s' "${VERSION_CODENAME:-noble}")"
    fi
    echo "deb ${mirror} ${codename} main restricted universe multiverse" >> /etc/apt/sources.list
  fi

  if has_universe_component; then
    echo "[ubuntu] universe 컴포넌트 활성화 완료."
  else
    echo "[ubuntu] 경고: universe 컴포넌트를 자동으로 활성화하지 못했습니다. asterisk 설치가 실패할 수 있습니다." >&2
  fi
}

enable_universe_component

echo "[ubuntu] apt-get update ..."
apt-get update

echo "[ubuntu] asterisk, openssl 설치 ..."
DEBIAN_FRONTEND=noninteractive apt-get install -y asterisk openssl || true

# 테스트 음원(hello-world, tt-monkeys, beep)용 패키지 — 실패해도 계속 진행
DEBIAN_FRONTEND=noninteractive apt-get install -y asterisk-core-sounds-en-gsm >/dev/null 2>&1 || true

# --- 바이너리 확인 (없으면 크게 실패) ---
if ! command -v asterisk >/dev/null 2>&1 && [ ! -x /usr/sbin/asterisk ]; then
  echo "[ubuntu] 오류: asterisk 바이너리를 찾을 수 없습니다. 설치에 실패했습니다." >&2
  exit 1
fi
if ! command -v openssl >/dev/null 2>&1; then
  echo "[ubuntu] 오류: openssl을 찾을 수 없습니다." >&2
  exit 1
fi

ASTERISK_BIN="$(command -v asterisk 2>/dev/null || echo /usr/sbin/asterisk)"
ASTERISK_VER="$("$ASTERISK_BIN" -V 2>/dev/null | head -n 1 || true)"
echo "[ubuntu] Asterisk 확인: ${ASTERISK_BIN} (${ASTERISK_VER:-버전 정보 없음})"

mkdir -p /etc/asterisk

# --- 원본 설정 백업 (최초 1회만, *.orig) ---
for f in pjsip.conf rtp.conf extensions.conf; do
  if [ -f "/etc/asterisk/$f" ] && [ ! -f "/etc/asterisk/$f.orig" ]; then
    cp -a "/etc/asterisk/$f" "/etc/asterisk/$f.orig"
    echo "[ubuntu] 기존 /etc/asterisk/$f → /etc/asterisk/$f.orig 백업"
  fi
done

ACCOUNTS_FILE="/root/.asterisk-accounts.txt"

# 알파벳+숫자만 12자리 (Linphone에서 손으로 입력하기 쉽게)
gen_pw() {
  openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | cut -c1-12
}

# 기존 계정 파일에 비밀번호가 있으면 그대로 유지 (재실행 시 계정 보존)
get_pw() {
  local ext="$1" pw=""
  if [ -f "$ACCOUNTS_FILE" ]; then
    pw="$(sed -n "s/^${ext}=//p" "$ACCOUNTS_FILE" | head -n 1 | tr -d '[:space:]')"
  fi
  if [ -z "$pw" ]; then
    pw="$(gen_pw)"
  fi
  printf '%s' "$pw"
}

PW_1001="$(get_pw 1001)"
PW_1002="$(get_pw 1002)"
PW_1003="$(get_pw 1003)"

# --- 계정 파일 저장 (chmod 600) ---
umask 077
cat > "$ACCOUNTS_FILE" <<ACCOUNTS
# termux-asterisk 로컬 내선 계정 (형식: 내선번호=비밀번호)
# 재실행 시 이 파일의 비밀번호를 그대로 유지합니다.
1001=${PW_1001}
1002=${PW_1002}
1003=${PW_1003}
ACCOUNTS
chmod 600 "$ACCOUNTS_FILE"
umask 022

# --- /etc/asterisk/pjsip.conf ---
write_endpoint() {
  local ext="$1" pw="$2"
  cat <<PJSIP

; ---- Extension ${ext} ----
[${ext}]
type=endpoint
context=from-internal
disallow=all
allow=ulaw,alaw
auth=auth${ext}
aors=${ext}
transport=transport-udp
callerid=Extension ${ext} <${ext}>

[auth${ext}]
type=auth
auth_type=userpass
username=${ext}
password=${pw}

[${ext}]
type=aor
max_contacts=5
PJSIP
}

{
  cat <<'PJSIP_HEADER'
; Generated by termux-asterisk install.sh
; 로컬 Wi-Fi 전용 PJSIP 설정 (UDP 5060)

[transport-udp]
type=transport
protocol=udp
bind=0.0.0.0:5060
PJSIP_HEADER
  write_endpoint 1001 "$PW_1001"
  write_endpoint 1002 "$PW_1002"
  write_endpoint 1003 "$PW_1003"
} > /etc/asterisk/pjsip.conf

# --- /etc/asterisk/rtp.conf ---
cat > /etc/asterisk/rtp.conf <<'RTPCONF'
; Generated by termux-asterisk install.sh
[general]
rtpstart=10000
rtpend=20000
strictrtp=no
RTPCONF

# --- /etc/asterisk/extensions.conf ---
cat > /etc/asterisk/extensions.conf <<'EXTCONF'
; Generated by termux-asterisk install.sh
[from-internal]

; ---- 로컬 SIP 내선끼리 통화 (1001, 1002, 1003) ----
exten => 1001,1,Dial(PJSIP/${EXTEN},30)
 same => n,Hangup()
exten => 1002,1,Dial(PJSIP/${EXTEN},30)
 same => n,Hangup()
exten => 1003,1,Dial(PJSIP/${EXTEN},30)
 same => n,Hangup()

; ---- 600: 에코 테스트 ----
exten => 600,1,Answer()
 same => n,Echo()
 same => n,Hangup()

; ---- 601: 소리 테스트 ----
exten => 601,1,Answer()
 same => n,Playback(hello-world)
 same => n,Playback(tt-monkeys)
 same => n,Hangup()

; ---- 116: 시간 안내 ----
exten => 116,1,Answer()
 same => n,Playback(beep)
 same => n,SayUnixTime(,,IMp)
 same => n,Playback(beep)
 same => n,Hangup()

; ---- 0077: 미니 IVR (1=원숭이 소리, 2=에코 테스트) ----
exten => 0077,1,Answer()
 same => n,Background(hello-world)
 same => n,WaitExten(5)
 same => n,Hangup()
exten => 1,1,Playback(tt-monkeys)
 same => n,Hangup()
exten => 2,1,Goto(600,1)
exten => i,1,Playback(beep)
 same => n,Hangup()
exten => t,1,Playback(beep)
 same => n,Hangup()
EXTCONF

# --- 요약 출력 ---
if [ -n "$WIFI_IP" ]; then
  SERVER_ADDR="${WIFI_IP}:5060"
else
  SERVER_ADDR="(이 기기의 Wi-Fi IP:5060 — Termux에서 ifconfig wlan0 로 확인)"
fi

echo
echo "============================================================"
echo "  Asterisk 로컬 SIP 서버 설치 완료!"
echo "============================================================"
echo "  서버 주소 (SIP 도메인) : ${SERVER_ADDR}"
echo "  전송 방식             : UDP 5060 / RTP 10000-20000"
echo "  계정 파일             : /root/.asterisk-accounts.txt (chmod 600)"
echo
echo "  내선 계정 (Linphone 사용자 이름 = 내선 번호)"
echo "    1001 : ${PW_1001}"
echo "    1002 : ${PW_1002}"
echo "    1003 : ${PW_1003}"
echo
echo "  테스트 번호"
echo "    1001 / 1002 / 1003 : 다른 내선으로 전화 걸기"
echo "    600                : 에코 테스트 (내 목소리가 그대로 들림)"
echo "    601                : 소리 테스트 (hello-world → tt-monkeys)"
echo "    116                : 시간 안내"
echo "    0077               : 미니 IVR (1 = 원숭이 소리, 2 = 에코 테스트)"
echo "============================================================"
echo
UBUNTU_SETUP

# --- 6. Termux 시작 스크립트 생성 ------------------------------------------
LAUNCHER="$HOME/start-asterisk.sh"
say "시작 스크립트를 만듭니다: $LAUNCHER"
cat > "$LAUNCHER" <<'LAUNCHER_EOF'
#!/usr/bin/env bash
# Asterisk 로컬 SIP 서버 시작 (Termux)
exec proot-distro login ubuntu -- asterisk -cvvv "$@"
LAUNCHER_EOF
chmod +x "$LAUNCHER"

echo
say "설치 완료! 다음 명령으로 서버를 시작하세요:"
echo "    ~/start-asterisk.sh"
if [ -n "$WIFI_IP" ]; then
  say "이 기기의 Wi-Fi IP: $WIFI_IP  (SIP 도메인: ${WIFI_IP}:5060)"
else
  say "Wi-Fi IP 확인: Termux에서 'ifconfig wlan0' 또는 'ip -4 addr show wlan0'"
fi
say "같은 Wi-Fi의 두 기기에서 Linphone으로 1001~1003에 등록한 뒤 서로 걸어 보세요."
say "자세한 내용: $REPO_URL"
