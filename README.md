# termux-asterisk ☎️

Android **Termux** 안의 `proot-distro` **Ubuntu 24.04 LTS** 컨테이너에 **로컬 Asterisk SIP 서버**를 한 줄로 설치하는 스크립트입니다.

- **루트(root) 권한 없음** — 일반 Termux 앱에서 실행
- **외부 SIP 트렁크·전화번호 없음** — 같은 Wi‑Fi에 연결된 기기끼리 **Linphone**으로 무료 통화 테스트
- 내선 `1001`, `1002`, `1003`과 에코/소리/시간/IVR 테스트 번호 제공
- 다시 실행해도 **기존 비밀번호와 계정을 유지**

> **왜 Debian이 아니라 Ubuntu 24.04인가요?**
> Debian 12(Bookworm)와 Debian 13(Trixie)은 `asterisk` 패키지를 더 이상 제공하지 않아 `E: Package 'asterisk' has no installation candidate` 오류가 납니다. Ubuntu 24.04 LTS(`noble`)는 `universe` 저장소에 `asterisk`(**1:20.6.0**)를 `arm64`용으로 제공하므로 Ubuntu 24.04 컨테이너를 사용합니다.
>
> 이전 버전 스크립트로 이미 Debian 컨테이너를 만들었다면, 지우는 명령은 맨 아래 [예전 Debian 컨테이너 정리](#예전-debian-컨테이너-정리)에 있습니다.

---

## 요구 사항

- Android 휴대폰/태블릿에 설치한 [Termux](https://f-droid.org/packages/com.termux/) (F‑Droid 버전 권장)
- 서버로 쓸 기기와 통화할 기기들이 **같은 Wi‑Fi**에 연결되어 있을 것
- Linphone (또는 SIP를 지원하는 다른 앱)을 설치한 다른 기기 1대 이상
- 저장 공간 수백 MB~1 GB 안팎과 인터넷 연결 (Ubuntu 이미지 및 Asterisk 패키지 다운로드용)

---

## 한 줄 설치

Termux를 열고 아래 명령을 그대로 붙여 넣으세요.

```bash
pkg install -y curl && bash <(curl -fsSL https://raw.githubusercontent.com/cheolgwongwon-crypto/termux-asterisk/main/install.sh)
```

설치 스크립트가 하는 일:

1. `proot-distro`가 없으면 `pkg install -y proot-distro`로 설치
2. `proot-distro` 버전을 확인해 Ubuntu 이미지 이름 결정
   - v5 이상: `ubuntu:24.04` (OCI 태그, 컨테이너 이름은 `ubuntu`로 생성됨)
   - v4 이하: `ubuntu` (레거시 별칭)
   - 이미 Ubuntu 컨테이너가 있으면 (`containers/ubuntu/rootfs` 또는 `installed-rootfs/ubuntu`) 새로 설치하지 않고 재사용
3. Ubuntu 안에서 `universe` 저장소가 활성화되어 있는지 확인(없으면 `ubuntu.sources`/`sources.list`에 추가)하고 `apt-get update` 후 `asterisk`, `openssl` 설치 (`asterisk` 바이너리가 없으면 오류로 중단)
4. 기존 `/etc/asterisk/{pjsip,rtp,extensions}.conf`가 있으면 최초 한 번만 `*.orig`로 백업
5. 내선 `1001`, `1002`, `1003`용 **무작위 비밀번호**(영문+숫자 12자리)를 생성해 계정 파일과 설정에 기록
   - 이미 `/root/.asterisk-accounts.txt`가 있으면 기존 비밀번호를 그대로 유지
6. `/etc/asterisk/pjsip.conf`, `rtp.conf`, `extensions.conf` 작성
7. 설치 요약(서버 Wi‑Fi IP 힌트, 포트 `5060`/UDP, 내선과 비밀번호) 출력
8. Termux 홈에 시작 스크립트 `~/start-asterisk.sh` 생성

> 처음 설치에는 몇 분 정도 걸릴 수 있습니다. 중간에 멈춘 것처럼 보여도 Termux를 닫지 말고 기다려 주세요.

---

## 설치 후: 서버 시작하기

```bash
~/start-asterisk.sh
```

- 이 스크립트는 내부적으로 `proot-distro login ubuntu -- asterisk -cvvv`를 실행합니다.
- Asterisk가 콘솔 창에 로그를 계속 출력하며 실행됩니다. **끄려면 `Ctrl + C`**.
- 다른 Termux 세션에서 상태를 확인하려면:

```bash
proot-distro login ubuntu -- asterisk -rx "core show channels"
```

### 이 기기의 Wi‑Fi IP 확인하기

Linphone의 SIP 도메인에 넣을 서버 주소입니다. Termux에서:

```bash
ifconfig wlan0
```

`ifconfig`가 없다면:

```bash
pkg install -y iproute2 && ip -4 addr show wlan0
```

`inet 192.168.x.x`처럼 보이는 주소가 서버 IP입니다. (설치 마지막 요약에도 표시됩니다.)

### 내선 비밀번호 다시 보기

```bash
proot-distro login ubuntu -- cat /root/.asterisk-accounts.txt
```

---

## Linphone 설정 (다른 기기에서)

통화할 기기(예: 친구 휴대폰, 태블릿)에 **Linphone**을 설치하고 SIP 계정을 추가합니다.

1. Linphone 실행 → **설정(톱니바퀴)** → **계정(Accounts)** → **+ SIP 계정 추가**
2. 아래처럼 입력합니다. (기기마다 서로 다른 내선을 쓰세요.)

   | 항목 | 값 |
   | --- | --- |
   | SIP 사용자 이름 (Username) | `1001` (다른 기기는 `1002`, `1003`) |
   | SIP 비밀번호 (Password) | 설치 요약에 나온 해당 내선의 비밀번호 |
   | SIP 도메인 (Domain / Server) | `192.168.x.x:5060` ← **서버 Termux 기기의 Wi‑Fi IP** |
   | 전송 방식 (Transport) | `UDP` |
   | 등록 만료 (Expires) | 기본값 (예: 3600) |

3. 계정이 **초록색(등록됨)** 으로 바뀌면 준비 완료입니다.
4. 두 기기에서 각각 `1001`, `1002`로 등록한 뒤, 한쪽에서 **`1002`**를 눌러 전화를 걸어 보세요.

> - SIP 도메인에 포트를 꼭 붙이세요: `192.168.0.25:5060`
> - 기기마다 **다른 내선**을 사용해야 서로 통화할 수 있습니다. (`1001`과 `1002`는 같은 내선에 동시에 등록하지 마세요.)
> - 서버 Termux 기기에서 `~/start-asterisk.sh`가 실행 중이어야 합니다.

---

## 테스트 번호

서버가 켜져 있을 때 Linphone에서 다이얼하면 됩니다.

| 번호 | 기능 | 동작 |
| --- | --- | --- |
| `1001` / `1002` / `1003` | 내선 통화 | 다른 내선으로 30초 동안 벨을 울립니다 (`Dial(PJSIP/${EXTEN},30)`) |
| `600` | 에코 테스트 | 내 말소리가 그대로 들려옵니다 (`Echo`) |
| `601` | 소리 테스트 | `hello-world` → `tt-monkeys` 순서로 재생 |
| `116` | 시간 안내 | `beep` → 현재 시각을 음성으로 안내 → `beep` |
| `0077` | 미니 IVR | `hello-world` 안내 후 5초 입력 대기. `1` = 원숭이 소리, `2` = `600` 에코 테스트, 잘못된 입력(`i`)·시간 초과(`t`) = `beep` 후 종료 |

---

## 문제 해결

### 서버에 연결이 안 돼요
- Termux에서 `~/start-asterisk.sh`가 **실행 중**인지 확인하세요.
- 두 기기가 **같은 Wi‑Fi**인지 확인하세요. (모바일 데이터가 아니라 Wi‑Fi)
- 공유기에서 **AP 격리(클라이언트 격리) / 게스트 네트워크**가 켜져 있으면 기기끼리 서로 접속할 수 없습니다. 같은 메인 Wi‑Fi를 쓰거나 AP 격리를 꺼 주세요.
- SIP 도메인에 `:5060`을 붙였는지, 전송 방식이 **UDP**인지 확인하세요.
- 서버 IP가 바뀌지 않았는지 `ifconfig wlan0`으로 다시 확인하세요.
- 필요한 포트: **UDP 5060** (SIP), **UDP 10000–20000** (RTP 음성)

### 통화는 연결되는데 소리가 안 들려요
- `rtp.conf`의 RTP 포트 범위(10000–20000)가 공유기 방화벽에서 막히지 않았는지 확인하세요.
- Linphone의 미디어 암호화(SRTP) 옵션을 끄고 기본 코덱(`ulaw`/`alaw`)을 사용해 보세요.

### 잠시 뒤 전화가 끊겨요 / 백그라운드에서 서버가 죽어요
- Android **배터리 최적화**가 Termux를 잠들게 할 수 있습니다.
  - 설정 → 앱 → Termux → 배터리 → **제한 없음(최적화 해제)** 으로 바꿔 주세요.
  - 일부 기기는 추가로 **자동 시작 허용**, **절전 모드 예외** 설정이 필요합니다.
- 서버 기기의 화면을 꺼 두면 Wi‑Fi가 절전으로 끊길 수 있습니다. Wi‑Fi를 **항상 연결**로 설정하거나 화면을 켜 두세요.
- Termux 알림의 **Acquire wakelock**을 켜 두면 도움이 됩니다.

### `asterisk` 패키지 설치 중 오류가 났어요
- `proot` 환경에는 **systemd가 없습니다.** 그래서 `systemctl` 관련 postinst 경고가 나올 수 있지만, 스크립트는 설치를 계속하고 마지막에 `asterisk` 바이너리가 실제로 있는지 확인합니다.
- `E: Package 'asterisk' has no installation candidate`가 나온다면 `universe` 저장소가 꺼져 있을 수 있습니다. 스크립트는 설치 전에 `universe`를 자동으로 확인·추가하지만, 직접 확인하려면:
  ```bash
  proot-distro login ubuntu -- grep -E '^(Components|deb )' /etc/apt/sources.list /etc/apt/sources.list.d/ubuntu.sources 2>/dev/null
  ```
- 바이너리가 정말 없다면 스크립트가 오류를 내고 멈춥니다. 이때 Termux를 다시 열고 한 줄 설치 명령을 다시 실행해 보세요.

### "Asterisk already running" 같은 오류가 나요
```bash
proot-distro login ubuntu -- asterisk -rx "core stop now"
```
실행 후 다시 `~/start-asterisk.sh`로 시작하세요.

### 설치를 처음부터 다시 하고 싶어요
- **비밀번호는 유지**한 채 설정만 다시 쓰려면: 한 줄 설치 명령을 다시 실행하세요. (`/root/.asterisk-accounts.txt`가 있으면 비밀번호를 그대로 사용)
- 원본 Asterisk 설정으로 되돌리려면 Ubuntu 안에서 `*.orig` 파일을 복원하세요:
  ```bash
  proot-distro login ubuntu -- bash -c 'cd /etc/asterisk && for f in pjsip.conf rtp.conf extensions.conf; do [ -f "$f.orig" ] && cp -a "$f.orig" "$f"; done'
  ```
- Ubuntu 컨테이너를 완전히 지우려면:
  ```bash
  proot-distro remove ubuntu
  ```

### 예전 Debian 컨테이너 정리
이전 버전 스크립트(Debian 12 기반)를 이미 실행했다면 예전 `debian` 컨테이너가 남아 있을 수 있습니다. 새 스크립트는 `ubuntu` 컨테이너를 따로 만들기 때문에 예전 컨테이너는 지워도 됩니다(선택 사항):

```bash
proot-distro remove debian
```

> `proot-distro list`로 설치된 컨테이너 목록을 확인할 수 있습니다. (v4에서는 `proot-distro list` 대신 컨테이너 폴더를 확인)

---

## 설치되는 파일 (Ubuntu 컨테이너 내부)

| 경로 | 설명 |
| --- | --- |
| `/etc/asterisk/pjsip.conf` | UDP 5060 트랜스포트, 내선 `1001`~`1003` endpoint/auth/aor |
| `/etc/asterisk/rtp.conf` | RTP 포트 `10000`–`20000`, `strictrtp=no` |
| `/etc/asterisk/extensions.conf` | `[from-internal]` 다이얼플랜 (내선, `600`, `601`, `116`, `0077`) |
| `/root/.asterisk-accounts.txt` | 내선 번호와 비밀번호 (`chmod 600`) — 재실행 시 유지용 |

Termux 홈에는 시작 스크립트 `~/start-asterisk.sh`가 만들어집니다.

---

## 면책 및 참고

- 이 프로젝트는 **로컬 Wi‑Fi 통화 테스트 학습용**입니다. 외부 전화망(PSTN) 연결이나 공개 인터넷 서비스 운영을 위한 보안 설정(방화벽, TLS, 강력한 비밀번호 정책 등)은 포함하지 않습니다.
- 실제 Android 기기/Termux에서의 동작은 기기·Android 버전·proot-distro 버전에 따라 조금씩 다를 수 있습니다.
