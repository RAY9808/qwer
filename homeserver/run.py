# -*- coding: utf-8 -*-
"""
홈서버용 실행기. PC 의 AI 앱이 SSH 로 이 파일을 실행하고 표준 입출력으로 통신한다.
포트를 열지 않으며, HomeData 의 Python 패키지는 읽기만 한다.

  python run.py dart | realestate   MCP 서버 실행(stdio)
  python run.py protect             설치 폴더 권한을 관리자와 현재 계정으로 제한
  python run.py keys                표준 입력의 JSON {"이름": "값"} 을 keys.json 에 저장
  python run.py check               패키지·인증키·외부 API 점검(인증키 값은 출력하지 않음)
"""
import importlib.util
import json
import os
import re
import site
import subprocess
import sys
from pathlib import Path

here = Path(__file__).resolve().parent
home_data = Path(os.environ.get("HOMEDATA_ROOT", "C:/ProgramData/HomeData"))
key_file = here / "keys.json"
KEY_NAMES = ("DART_API_KEY", "VWORLD_API_KEY", "VWORLD_DOMAIN", "DATA_GO_KR_KEY")


def read_keys() -> dict:
    return json.loads(key_file.read_text(encoding="utf-8")) if key_file.exists() else {}


def load(name: str):
    """인증키를 환경변수로 넣은 뒤 <name>/server.py 를 불러온다."""
    site.addsitedir(str(home_data / "env/Lib/site-packages"))
    os.environ.update(read_keys())
    spec = importlib.util.spec_from_file_location(name + "_server", here / name / "server.py")
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def protect() -> None:
    # 한글 계정 이름의 인코딩 문제를 피하려고 이름 대신 SID 를 쓴다.
    output = subprocess.check_output(["whoami", "/user", "/fo", "csv", "/nh"])
    sid = re.search(rb"S-1-[0-9-]+", output).group().decode()
    subprocess.run(
        ["icacls", str(here), "/inheritance:r", "/grant:r", "*S-1-5-18:(OI)(CI)F",
         "*S-1-5-32-544:(OI)(CI)F", "*" + sid + ":(OI)(CI)F"],
        check=True, stdout=subprocess.DEVNULL,
    )
    print("protect: ok")


def save_keys() -> None:
    new = json.loads(sys.stdin.buffer.read().decode("utf-8-sig"))
    keys = read_keys()
    keys.update({k: str(v).strip() for k, v in new.items() if k in KEY_NAMES and str(v).strip()})
    temp = key_file.with_suffix(".tmp")
    temp.write_text(json.dumps(keys), encoding="utf-8")
    temp.replace(key_file)
    print("keys: " + (", ".join(sorted(keys)) or "none"))


def check() -> int:
    failed = 0

    def step(label, fn):
        nonlocal failed
        try:
            fn()
            print("OK   " + label)
        except Exception as exc:
            failed += 1
            print("FAIL %s: %s" % (label, str(exc).splitlines()[0][:200]))

    def dart():
        load("dart")._json_blocking("company.json", {"corp_code": "00126380"})

    def vworld():
        data = load("realestate")._ned("getIndvdLandPriceAttr", "1168010100107370000", stdrYear="2024")
        if not (data.get("indvdLandPrices") or {}).get("field"):
            raise RuntimeError("공시지가가 없는 응답 " + json.dumps(data, ensure_ascii=False)[:150])

    def trades():
        load("realestate")._rtms_blocking("land_trade", "11110", "202409", 1, "", 1)

    step("OpenDART", dart)
    step("VWorld", vworld)
    if read_keys().get("DATA_GO_KR_KEY"):
        step("data.go.kr", trades)
    else:
        print("SKIP data.go.kr (DATA_GO_KR_KEY)")
    return 1 if failed else 0


if __name__ == "__main__":
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    if command in ("dart", "realestate"):
        load(command).mcp.run(transport="stdio")
    elif command == "protect":
        protect()
    elif command == "keys":
        save_keys()
    elif command == "check":
        sys.exit(check())
    else:
        sys.exit(__doc__)
