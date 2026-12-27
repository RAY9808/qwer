# 홈서버 설치 (내 PC 전용)

DART·부동산 MCP 서버를 Windows 홈서버에 두고, 홈리걸과 같이 **Tailscale + SSH** 로 실행합니다.
포트를 열지 않으므로 claude.ai 웹·휴대폰에서는 쓸 수 없습니다.

    PC 의 AI 앱 ── ssh homeserver ──> C:\ProgramData\PublicDataMCP\run.py ──> 공공 API

## 준비

- PC 에서 `ssh homeserver` 가 비밀번호 없이 연결될 것(홈리걸을 쓰는 PC 라면 이미 되어 있음)
- 서버의 `C:\ProgramData\HomeData` 에 Python 과 `mcp`, `uvicorn` 이 있을 것(읽기만 함)

## 설치

1. PC 에서 `homeserver\install.cmd` 를 실행합니다.
2. 인증키 3개를 붙여 넣습니다(화면에 표시되지 않음). 엔터만 누르면 기존 값을 유지합니다.
3. `VWORLD_DOMAIN` 에는 브이월드 인증키에 등록한 서비스 URL 을 `https://` 없이 넣습니다.
4. OpenDART, VWorld, data.go.kr 이 `OK` 인지 확인합니다.
5. Codex 또는 Claude Desktop 을 완전히 종료했다가 다시 엽니다.

인증키는 서버의 `PublicDataMCP\keys.json` 에만 저장하고, 폴더 접근은 SYSTEM·관리자·SSH 계정으로 제한합니다.
PC 의 앱 설정은 고치기 전에 같은 폴더에 `.bak` 으로 백업합니다.

다른 PC 에 추가하거나 코드를 갱신할 때는 `install.cmd -SkipKeys` 를 실행합니다.

## 제거

PC 앱 설정에서 `home_dart`, `home_realestate` 항목을 지우고 서버의 `C:\ProgramData\PublicDataMCP` 폴더를 삭제합니다.
HomeData 는 변경하지 않으므로 되돌릴 것이 없습니다.
