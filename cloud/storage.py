"""Persistent JSON storage for DNF Helper Cloud Hosting Server."""

from __future__ import annotations

import asyncio
import json
import os
import re
import secrets
from datetime import datetime, timedelta, timezone, tzinfo
from pathlib import Path
from typing import Any, Callable, Optional
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from iyuu import parse_iyuu_tokens


def _load_shanghai_tz() -> tzinfo:
    try:
        return ZoneInfo("Asia/Shanghai")
    except ZoneInfoNotFoundError:
        return timezone(timedelta(hours=8))


TZ_SHANGHAI = _load_shanghai_tz()
_TIME_RE = re.compile(r"^(\d{1,2}):(\d{2})$")
_DATE_ONLY_RE = re.compile(r"^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$")
_DATE_TIME_RE = re.compile(
    r"^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})[T ](\d{1,2}):(\d{2})(?::(\d{2})(?:\.(\d{1,6}))?)?(Z|[+-]\d{2}:?\d{2})?$",
    re.IGNORECASE,
)
_LEGACY_NAME_EXPIRY_RE = re.compile(
    r"[（(]\s*(?:(\d{4})\s*[-/.年]\s*)?(\d{1,2})\s*[-/.月]\s*(\d{1,2})\s*日?\s*(?:止|截止|结束)\s*[）)]\s*$"
)
_HTTP_URL_RE = re.compile(r"^https?://[^\s/$.?#].[^\s]*$", re.IGNORECASE)

_STEP_KIND_ALIASES: dict[str, str] = {
    "ams": "ams",
    "ide": "ide",
    "ide_bind": "ide_bind",
    "idebind": "ide_bind",
    "ceiba": "ceiba",
    "chronicle": "chronicle",
    "helper_act": "helper_act",
    "helperact": "helper_act",
    "http": "http",
}

_MAX_EXPIRY_CACHE = 256
_NORMALIZED_EXPIRY_CACHE: dict[str, Optional[str]] = {}
_PARSED_EXPIRY_CACHE: dict[str, Optional[datetime]] = {}


def normalize_step_kind(raw_kind: Any) -> Optional[str]:
    key = str(raw_kind or "").strip().lower()
    return _STEP_KIND_ALIASES.get(key)


def now_shanghai_iso(now: Optional[datetime] = None) -> str:
    current = (now or datetime.now(TZ_SHANGHAI)).astimezone(TZ_SHANGHAI)
    return current.isoformat(timespec="seconds")


def normalize_expires_at(raw: Any, *, strict: bool = False) -> Optional[str]:
    if raw is None:
        return None
    text = str(raw).strip()
    if not text:
        return None
    if text in _NORMALIZED_EXPIRY_CACHE:
        cached = _NORMALIZED_EXPIRY_CACHE[text]
        if cached is None and strict:
            raise ValueError(f"无效的活动截止时间格式：{text}（应为 YYYY-MM-DD 或 ISO 时间）")
        return cached

    def _remember(val: Optional[str]) -> Optional[str]:
        if len(_NORMALIZED_EXPIRY_CACHE) >= _MAX_EXPIRY_CACHE:
            _NORMALIZED_EXPIRY_CACHE.clear()
        _NORMALIZED_EXPIRY_CACHE[text] = val
        return val

    date_match = _DATE_ONLY_RE.match(text)
    if date_match:
        year, month, day = (int(date_match.group(1)), int(date_match.group(2)), int(date_match.group(3)))
        try:
            datetime(year, month, day)
        except ValueError as exc:
            _remember(None)
            if strict:
                raise ValueError(f"无效的活动截止日期：{text}") from exc
            return None
        return _remember(f"{year:04d}-{month:02d}-{day:02d}")

    dt_match = _DATE_TIME_RE.match(text)
    if dt_match:
        year = int(dt_match.group(1))
        month = int(dt_match.group(2))
        day = int(dt_match.group(3))
        hour = int(dt_match.group(4))
        minute = int(dt_match.group(5))
        second = int(dt_match.group(6)) if dt_match.group(6) is not None else 0
        frac = dt_match.group(7) or ""
        tz = dt_match.group(8) or ""
        if not tz:
            tz = "+08:00"
        elif tz.upper() == "Z":
            tz = "Z"
        elif ":" not in tz:
            tz = f"{tz[:3]}:{tz[3:]}"
        frac_part = f".{frac}" if frac else ""
        normalized = f"{year:04d}-{month:02d}-{day:02d}T{hour:02d}:{minute:02d}:{second:02d}{frac_part}{tz}"
        try:
            datetime.fromisoformat(normalized.replace("Z", "+00:00"))
        except ValueError as exc:
            _remember(None)
            if strict:
                raise ValueError(f"无效的活动截止时间：{text}") from exc
            return None
        return _remember(normalized)

    _remember(None)
    if strict:
        raise ValueError(f"无效的活动截止时间格式：{text}（应为 YYYY-MM-DD 或 ISO 时间）")
    return None


def parse_activity_expiry(raw: Any) -> Optional[datetime]:
    normalized = normalize_expires_at(raw, strict=False)
    if not normalized:
        return None
    if normalized in _PARSED_EXPIRY_CACHE:
        return _PARSED_EXPIRY_CACHE[normalized]

    resolved: Optional[datetime]
    date_match = _DATE_ONLY_RE.match(normalized)
    if date_match:
        year, month, day = (int(date_match.group(1)), int(date_match.group(2)), int(date_match.group(3)))
        resolved = datetime(year, month, day, tzinfo=TZ_SHANGHAI) + timedelta(days=1)
    else:
        try:
            resolved = datetime.fromisoformat(normalized.replace("Z", "+00:00")).astimezone(TZ_SHANGHAI)
        except ValueError:
            resolved = None

    if len(_PARSED_EXPIRY_CACHE) >= _MAX_EXPIRY_CACHE:
        _PARSED_EXPIRY_CACHE.clear()
    _PARSED_EXPIRY_CACHE[normalized] = resolved
    return resolved


def infer_expires_at_from_name(
    name: str,
    *,
    reference_iso: Optional[str] = None,
    now: Optional[datetime] = None,
) -> Optional[str]:
    match = _LEGACY_NAME_EXPIRY_RE.search(str(name or "").strip())
    if not match:
        return None
    month = int(match.group(2))
    day = int(match.group(3))
    if match.group(1):
        year = int(match.group(1))
    else:
        ref_dt: Optional[datetime] = None
        if reference_iso:
            try:
                parsed = datetime.fromisoformat(str(reference_iso).strip().replace("Z", "+00:00"))
                if parsed.tzinfo is None:
                    parsed = parsed.replace(tzinfo=TZ_SHANGHAI)
                ref_dt = parsed.astimezone(TZ_SHANGHAI)
            except ValueError:
                ref_dt = None
        if ref_dt is None:
            ref_dt = (now or datetime.now(TZ_SHANGHAI)).astimezone(TZ_SHANGHAI)
        year = ref_dt.year
        if ref_dt.month >= 11 and month <= 2:
            year += 1
        elif ref_dt.month <= 2 and month >= 11:
            year -= 1
    try:
        datetime(year, month, day)
    except ValueError:
        return None
    return f"{year:04d}-{month:02d}-{day:02d}"


def is_activity_expired(activity: dict[str, Any], *, now: Optional[datetime] = None) -> bool:
    if not isinstance(activity, dict):
        return False
    expiry = parse_activity_expiry(activity.get("expiresAt"))
    if expiry is None:
        return False
    current = (now or datetime.now(TZ_SHANGHAI)).astimezone(TZ_SHANGHAI)
    return current >= expiry


def hydrate_and_prune_activities(
    activities: list[dict[str, Any]],
    *,
    defaults_by_id: Optional[dict[str, dict[str, Any]]] = None,
    backfill_legacy: bool = False,
    now: Optional[datetime] = None,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]], bool]:
    current = (now or datetime.now(TZ_SHANGHAI)).astimezone(TZ_SHANGHAI)
    active: list[dict[str, Any]] = []
    removed: list[dict[str, Any]] = []
    changed = False

    for raw_item in activities:
        if not isinstance(raw_item, dict):
            changed = True
            continue
        item = dict(raw_item)
        raw_exp = item.get("expiresAt")
        normalized = normalize_expires_at(raw_exp, strict=False)
        if normalized is None and backfill_legacy:
            act_id = str(item.get("id") or "").strip()
            default_item = (defaults_by_id or {}).get(act_id)
            if isinstance(default_item, dict):
                normalized = normalize_expires_at(default_item.get("expiresAt"), strict=False)
            if normalized is None:
                normalized = infer_expires_at_from_name(
                    str(item.get("name") or ""),
                    reference_iso=str(item.get("createdAt") or item.get("updatedAt") or ""),
                    now=current,
                )
        if normalized:
            if item.get("expiresAt") != normalized:
                item["expiresAt"] = normalized
                changed = True
        elif "expiresAt" in item:
            item.pop("expiresAt", None)
            changed = True

        if is_activity_expired(item, now=current):
            removed.append(item)
            changed = True
        else:
            active.append(item)

    return active, removed, changed


def validate_schedule_times(raw_times: Any) -> list[str]:
    """Validate and sort deduplicated HH:MM strings in 24h format."""
    if not isinstance(raw_times, list):
        raise ValueError("scheduleTimes 必须为时间字符串数组")
    normalized: set[str] = set()
    for item in raw_times:
        text = str(item or "").strip()
        if not text:
            continue
        match = _TIME_RE.match(text)
        if not match:
            raise ValueError(f"无效的时间格式：{text}（应为 HH:MM）")
        hour = int(match.group(1))
        minute = int(match.group(2))
        if not (0 <= hour <= 23 and 0 <= minute <= 59):
            raise ValueError(f"时间超出范围：{text}")
        normalized.add(f"{hour:02d}:{minute:02d}")
    return sorted(normalized)


def _is_valid_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def validate_activity_step(
    raw_step: Any,
    *,
    activity_name: str,
    step_index: int,
) -> dict[str, Any]:
    if not isinstance(raw_step, dict):
        raise ValueError(f"活动「{activity_name}」的第 {step_index + 1} 步不是有效的 JSON 对象")

    step_id = str(raw_step.get("id") or "").strip()
    step_name = str(raw_step.get("name") or "").strip()
    label = f"「{step_name}」" if step_name else f"第 {step_index + 1} 步"
    if not step_id or not step_name:
        raise ValueError(f"活动「{activity_name}」的{label}缺少 id 或 name")

    raw_kind = str(raw_step.get("kind") or "").strip()
    kind = normalize_step_kind(raw_kind)
    if kind is None:
        raise ValueError(f'活动「{activity_name}」的步骤{label}包含未知类型 "{raw_kind}"')

    delay_ms = raw_step.get("delayMs")
    if delay_ms is not None and (not _is_valid_int(delay_ms) or delay_ms < 0):
        raise ValueError(f"活动「{activity_name}」的步骤{label} delayMs 必须为非负整数")

    max_retries = raw_step.get("maxRetries")
    if max_retries is not None and (
        not _is_valid_int(max_retries)
        or max_retries < 0
        or max_retries > 10
    ):
        raise ValueError(f"活动「{activity_name}」的步骤{label} maxRetries 必须在 0~10 之间")

    def _require_section(section_key: str) -> dict[str, Any]:
        sec = raw_step.get(section_key)
        if not isinstance(sec, dict):
            raise ValueError(f"活动「{activity_name}」的步骤{label}缺少 {section_key} 配置对象")
        return sec

    def _require_fields(sec: dict[str, Any], section_key: str, fields: tuple[str, ...]) -> None:
        for f_name in fields:
            if not str(sec.get(f_name) or "").strip():
                raise ValueError(
                    f"活动「{activity_name}」的步骤{label}（{section_key}）缺少必填字段 {f_name}"
                )

    if kind == "ams":
        _require_fields(_require_section("ams"), "ams", ("iActivityId", "iFlowId"))
    elif kind == "ide":
        _require_fields(_require_section("ide"), "ide", ("iChartId", "sIdeToken"))
    elif kind == "ide_bind":
        _require_fields(
            _require_section("ideBind"),
            "ideBind",
            ("queryChartId", "queryToken", "commitChartId", "commitToken"),
        )
    elif kind == "ceiba":
        _require_fields(_require_section("ceiba"), "ceiba", ("actId", "flowId"))
    elif kind == "chronicle":
        sec = raw_step.get("chronicle")
        if sec is not None and not isinstance(sec, dict):
            raise ValueError(f"活动「{activity_name}」的步骤{label} chronicle 配置必须为对象")
    elif kind == "helper_act":
        cfg = _require_section("helperAct")
        _require_fields(cfg, "helperAct", ("activityId",))
        catalog = cfg.get("exchangeCatalog")
        if catalog is not None:
            if not isinstance(catalog, list):
                raise ValueError(f"活动「{activity_name}」的步骤{label} exchangeCatalog 必须为数组")
            seen_keys: set[str] = set()
            for entry in catalog:
                if not isinstance(entry, dict):
                    raise ValueError(f"活动「{activity_name}」的步骤{label} exchangeCatalog 包含非对象项")
                item_key = str(entry.get("key") or "").strip()
                item_label = str(entry.get("label") or "").strip()
                if not item_key or not item_label:
                    raise ValueError(
                        f"活动「{activity_name}」的步骤{label} exchangeCatalog 项缺少 key 或 label"
                    )
                if item_key in seen_keys:
                    raise ValueError(
                        f'活动「{activity_name}」的步骤{label} exchangeCatalog 存在重复 key "{item_key}"'
                    )
                seen_keys.add(item_key)
    elif kind == "http":
        cfg = _require_section("http")
        _require_fields(cfg, "http", ("url",))
        url = str(cfg.get("url") or "").strip()
        if not _HTTP_URL_RE.match(url):
            raise ValueError(f"活动「{activity_name}」的步骤{label}包含无效的 HTTP URL：{url}")

    normalized_step = dict(raw_step)
    normalized_step["id"] = step_id
    normalized_step["name"] = step_name
    normalized_step["kind"] = kind
    return normalized_step


def validate_activities_payload(raw: Any) -> list[dict[str, Any]]:
    """Validate uploaded cloud activities JSON (list or {'activities': [...]})"""
    if isinstance(raw, dict) and isinstance(raw.get("activities"), list):
        items = raw["activities"]
    elif isinstance(raw, list):
        items = raw
    else:
        raise ValueError("活动 JSON 格式无效：需要活动数组或包含 activities 字段的对象")

    cleaned: list[dict[str, Any]] = []
    seen_ids: set[str] = set()
    for idx, item in enumerate(items):
        if not isinstance(item, dict):
            raise ValueError(f"第 {idx + 1} 项不是有效的 JSON 对象")
        act_id = str(item.get("id") or "").strip()
        act_name = str(item.get("name") or "").strip()
        steps = item.get("steps")
        if not act_id or not act_name:
            raise ValueError(f"第 {idx + 1} 项缺少 id 或 name")
        if act_id in seen_ids:
            raise ValueError(f'活动列表中存在重复的活动 ID "{act_id}"')
        seen_ids.add(act_id)
        if not isinstance(steps, list):
            raise ValueError(f"活动「{act_name}」缺少 steps 数组")
        validated_steps = [
            validate_activity_step(raw_step, activity_name=act_name, step_index=s_idx)
            for s_idx, raw_step in enumerate(steps)
        ]
        normalized_item = dict(item)
        normalized_item["id"] = act_id
        normalized_item["name"] = act_name
        normalized_item["steps"] = validated_steps
        if "expiresAt" in normalized_item:
            normalized_exp = normalize_expires_at(normalized_item.get("expiresAt"), strict=True)
            if normalized_exp:
                normalized_item["expiresAt"] = normalized_exp
            else:
                normalized_item.pop("expiresAt", None)
        cleaned.append(normalized_item)

    if not cleaned:
        raise ValueError("活动列表不能为空")
    return cleaned


def filter_expired_activities(
    activities: list[dict[str, Any]],
    *,
    now: Optional[datetime] = None,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    active, removed, _ = hydrate_and_prune_activities(
        activities,
        backfill_legacy=False,
        now=now,
    )
    return active, removed


def mask_token(token: str) -> str:
    clean = token.strip()
    if not clean:
        return ""
    if len(clean) <= 10:
        return "*" * len(clean)
    return f"{clean[:6]}...{clean[-4:]}"


class CloudStorage:
    """Thread/async-safe atomic JSON persistence under DATA_DIR."""

    def __init__(
        self,
        data_dir: Optional[str | Path] = None,
        default_activities_path: Optional[str | Path] = None,
        now_fn: Optional[Callable[[], datetime]] = None,
    ) -> None:
        env_dir = os.environ.get("DATA_DIR", "/data")
        self.data_dir = Path(data_dir if data_dir is not None else env_dir)
        env_def = os.environ.get("DEFAULT_ACTIVITIES_PATH")
        self.default_activities_path = Path(
            default_activities_path
            if default_activities_path is not None
            else (env_def or Path(__file__).resolve().parent / "default_activities.json")
        )
        self._now_fn = now_fn or (lambda: datetime.now(TZ_SHANGHAI))

        self.config_path = self.data_dir / "config.json"
        self.accounts_path = self.data_dir / "accounts.json"
        self.activities_path = self.data_dir / "activities.json"
        self.history_path = self.data_dir / "history.json"

        self._lock = asyncio.Lock()
        self._config: dict[str, Any] = {}
        self._accounts: dict[str, dict[str, Any]] = {}
        self._activities_doc: dict[str, Any] = {}
        self._history: list[dict[str, Any]] = []
        self._cached_defaults: Optional[list[dict[str, Any]]] = None
        self._next_expiry_at: Optional[datetime] = None
        self._has_dirty_expiry: bool = False

    def current_time(self) -> datetime:
        return self._now_fn().astimezone(TZ_SHANGHAI)

    def _refresh_expiry_horizon(self) -> None:
        activities = self._activities_doc.get("activities")
        if not isinstance(activities, list):
            self._next_expiry_at = None
            self._has_dirty_expiry = False
            return
        earliest: Optional[datetime] = None
        dirty = False
        for item in activities:
            if not isinstance(item, dict):
                dirty = True
                continue
            if "expiresAt" not in item:
                continue
            raw_exp = item.get("expiresAt")
            normalized = normalize_expires_at(raw_exp, strict=False)
            if normalized != raw_exp:
                dirty = True
            exp_dt = parse_activity_expiry(normalized) if normalized else None
            if exp_dt is not None and (earliest is None or exp_dt < earliest):
                earliest = exp_dt
        self._next_expiry_at = earliest
        self._has_dirty_expiry = dirty

    def _read_json(self, path: Path) -> Any:
        with path.open("r", encoding="utf-8") as fh:
            return json.load(fh)

    def _write_json_atomic(self, path: Path, payload: Any) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = path.with_suffix(f"{path.suffix}.tmp")
        with tmp_path.open("w", encoding="utf-8") as fh:
            json.dump(payload, fh, ensure_ascii=False, indent=2)
            fh.write("\n")
        os.replace(tmp_path, path)

    async def _write_json_atomic_async(self, path: Path, payload: Any) -> None:
        await asyncio.to_thread(self._write_json_atomic, path, payload)

    def _load_default_activities(self) -> list[dict[str, Any]]:
        if self._cached_defaults is not None:
            return [dict(item) for item in self._cached_defaults]
        if not self.default_activities_path.exists():
            return []
        raw = self._read_json(self.default_activities_path)
        if isinstance(raw, list):
            self._cached_defaults = [dict(item) for item in raw if isinstance(item, dict)]
            return [dict(item) for item in self._cached_defaults]
        return []

    async def init(self) -> None:
        async with self._lock:
            self.data_dir.mkdir(parents=True, exist_ok=True)

            # 1. Config
            default_config = {
                "apiKey": os.environ.get("DNF_API_KEY") or f"dnf_{secrets.token_urlsafe(24)}",
                "scheduleEnabled": True,
                "scheduleTimes": ["12:00"],
                "timezone": "Asia/Shanghai",
                "iyuuToken": os.environ.get("IYUU_TOKEN", ""),
                "iyuuNotifyMode": "always",
                "minDelayMs": 900,
                "maxDelayMs": 1600,
                "defaultMaxRetries": 2,
                "stopOnAuthExpired": True,
            }
            if self.config_path.exists():
                loaded = self._read_json(self.config_path)
                if isinstance(loaded, dict):
                    merged = {**default_config, **loaded}
                    if not str(merged.get("apiKey") or "").strip():
                        merged["apiKey"] = default_config["apiKey"]
                    self._config = merged
                else:
                    self._config = default_config
                self._write_json_atomic(self.config_path, self._config)
            else:
                self._config = default_config
                self._write_json_atomic(self.config_path, self._config)

            # 2. Accounts
            if self.accounts_path.exists():
                loaded_acc = self._read_json(self.accounts_path)
                self._accounts = loaded_acc if isinstance(loaded_acc, dict) else {}
            else:
                self._accounts = {}
                self._write_json_atomic(self.accounts_path, self._accounts)

            # 3. Activities
            current_now = self.current_time()
            loaded_act: Optional[dict[str, Any]] = None
            if self.activities_path.exists():
                raw_act = self._read_json(self.activities_path)
                if isinstance(raw_act, dict) and isinstance(raw_act.get("activities"), list):
                    loaded_act = raw_act
            raw_defaults = self._load_default_activities()
            defaults_by_id = {
                str(a.get("id") or "").strip(): a
                for a in raw_defaults
                if isinstance(a, dict) and str(a.get("id") or "").strip()
            }
            active_defaults, _, _ = hydrate_and_prune_activities(
                raw_defaults,
                backfill_legacy=False,
                now=current_now,
            )
            if loaded_act and isinstance(loaded_act.get("activities"), list):
                if loaded_act.get("source") == "default" and raw_defaults:
                    if loaded_act.get("activities") != active_defaults:
                        self._activities_doc = {
                            "version": int(loaded_act.get("version") or 1) + 1,
                            "updatedAt": now_shanghai_iso(current_now),
                            "source": "default",
                            "activities": active_defaults,
                        }
                        self._write_json_atomic(self.activities_path, self._activities_doc)
                    else:
                        self._activities_doc = loaded_act
                else:
                    pruned, removed, changed = hydrate_and_prune_activities(
                        loaded_act.get("activities") or [],
                        defaults_by_id=defaults_by_id,
                        backfill_legacy=True,
                        now=current_now,
                    )
                    if changed:
                        self._activities_doc = {
                            "version": int(loaded_act.get("version") or 1) + (1 if removed else 0),
                            "updatedAt": now_shanghai_iso(current_now),
                            "source": loaded_act.get("source", "custom"),
                            "activities": pruned,
                        }
                        self._write_json_atomic(self.activities_path, self._activities_doc)
                    else:
                        self._activities_doc = loaded_act
            else:
                self._activities_doc = {
                    "version": 1,
                    "updatedAt": now_shanghai_iso(current_now),
                    "source": "default",
                    "activities": active_defaults,
                }
                self._write_json_atomic(self.activities_path, self._activities_doc)
            self._refresh_expiry_horizon()

            # 4. History
            if self.history_path.exists():
                loaded_hist = self._read_json(self.history_path)
                self._history = loaded_hist if isinstance(loaded_hist, list) else []
            else:
                self._history = []
                self._write_json_atomic(self.history_path, self._history)

    def get_config(self) -> dict[str, Any]:
        return dict(self._config)

    async def update_config(
        self,
        *,
        new_api_key: Optional[str] = None,
        schedule_enabled: Optional[bool] = None,
        schedule_times: Optional[list[str]] = None,
        iyuu_token: Optional[str] = None,
        iyuu_notify_mode: Optional[str] = None,
        min_delay_ms: Optional[int] = None,
        max_delay_ms: Optional[int] = None,
    ) -> dict[str, Any]:
        async with self._lock:
            next_cfg = dict(self._config)
            if new_api_key is not None:
                clean_key = new_api_key.strip()
                if len(clean_key) < 8:
                    raise ValueError("API Key 长度不能少于 8 位")
                next_cfg["apiKey"] = clean_key
            if schedule_enabled is not None:
                next_cfg["scheduleEnabled"] = bool(schedule_enabled)
            if schedule_times is not None:
                next_cfg["scheduleTimes"] = validate_schedule_times(schedule_times)
            if iyuu_token is not None:
                next_cfg["iyuuToken"] = iyuu_token.strip()
            if iyuu_notify_mode is not None:
                if iyuu_notify_mode not in ("always", "error_only", "off"):
                    raise ValueError("iyuuNotifyMode 必须为 always、error_only 或 off")
                next_cfg["iyuuNotifyMode"] = iyuu_notify_mode
            if min_delay_ms is not None:
                next_cfg["minDelayMs"] = max(0, min(10000, int(min_delay_ms)))
            if max_delay_ms is not None:
                next_cfg["maxDelayMs"] = max(next_cfg["minDelayMs"], min(20000, int(max_delay_ms)))

            self._config = next_cfg
            await self._write_json_atomic_async(self.config_path, self._config)
            return dict(self._config)

    def get_activities_doc(self) -> dict[str, Any]:
        return {
            "version": self._activities_doc.get("version", 1),
            "updatedAt": self._activities_doc.get("updatedAt", now_shanghai_iso()),
            "source": self._activities_doc.get("source", "default"),
            "activities": list(self._activities_doc.get("activities") or []),
        }

    async def set_activities(
        self,
        activities: list[dict[str, Any]],
        *,
        source: str = "custom",
    ) -> dict[str, Any]:
        async with self._lock:
            current_now = self.current_time()
            active, _, _ = hydrate_and_prune_activities(
                activities,
                backfill_legacy=False,
                now=current_now,
            )
            current_ver = int(self._activities_doc.get("version") or 1)
            self._activities_doc = {
                "version": current_ver + 1,
                "updatedAt": now_shanghai_iso(current_now),
                "source": source,
                "activities": active,
            }
            self._refresh_expiry_horizon()
            await self._write_json_atomic_async(self.activities_path, self._activities_doc)
            return self.get_activities_doc()

    async def purge_expired_activities(self) -> list[dict[str, Any]]:
        current_now = self.current_time()
        if not self._has_dirty_expiry and (
            self._next_expiry_at is None or current_now < self._next_expiry_at
        ):
            return []
        async with self._lock:
            current_now = self.current_time()
            if not self._has_dirty_expiry and (
                self._next_expiry_at is None or current_now < self._next_expiry_at
            ):
                return []
            current_list = list(self._activities_doc.get("activities") or [])
            active, removed, changed = hydrate_and_prune_activities(
                current_list,
                backfill_legacy=False,
                now=current_now,
            )
            if not changed:
                self._refresh_expiry_horizon()
                return []
            current_ver = int(self._activities_doc.get("version") or 1)
            self._activities_doc = {
                "version": current_ver + (1 if removed else 0),
                "updatedAt": now_shanghai_iso(current_now),
                "source": self._activities_doc.get("source", "default"),
                "activities": active,
            }
            self._refresh_expiry_horizon()
            await self._write_json_atomic_async(self.activities_path, self._activities_doc)
            return removed

    async def reset_activities(self) -> dict[str, Any]:
        defaults = self._load_default_activities()
        if not defaults:
            raise ValueError("未找到内置 default_activities.json")
        active, _ = filter_expired_activities(defaults, now=self.current_time())
        return await self.set_activities(active, source="default")

    def list_accounts_raw(self) -> list[dict[str, Any]]:
        return [dict(v) for v in self._accounts.values()]

    def get_account_raw(self, uin: str) -> Optional[dict[str, Any]]:
        item = self._accounts.get(uin)
        return dict(item) if item is not None else None

    @staticmethod
    def sanitize_account(entry: dict[str, Any]) -> dict[str, Any]:
        account = entry.get("account") or {}
        helper = account.get("helperAuth") or {}
        cookies = entry.get("cookies") or []
        has_helper = bool(
            str(helper.get("userId") or "").strip()
            and str(helper.get("token") or "").strip()
        )
        tokens = parse_iyuu_tokens(str(entry.get("iyuuToken") or ""))
        return {
            "uin": entry.get("uin") or "",
            "label": entry.get("label") or account.get("nickname") or entry.get("uin") or "",
            "nickname": account.get("nickname") or "",
            "avatarUrl": account.get("avatarUrl") or "",
            "areaId": account.get("areaId") or "",
            "areaName": account.get("areaName") or "",
            "roleId": account.get("roleId") or "",
            "roleName": account.get("roleName") or "",
            "enabled": entry.get("enabled", True),
            "hasHelperAuth": has_helper,
            "hasIyuuToken": bool(tokens),
            "iyuuTokenCount": len(tokens),
            "iyuuTokenMasked": ", ".join(mask_token(t) for t in tokens),
            "cookieCount": len(cookies),
            "updatedAt": entry.get("updatedAt") or "",
            "authStatus": entry.get("authStatus"),
            "exchangePriorities": account.get("exchangePriorities") if isinstance(account.get("exchangePriorities"), dict) else {},
            "lastRunAt": entry.get("lastRunAt"),
            "lastSummary": entry.get("lastSummary"),
        }

    def list_accounts_sanitized(self) -> list[dict[str, Any]]:
        items = [self.sanitize_account(v) for v in self._accounts.values()]
        items.sort(key=lambda x: x.get("updatedAt") or "", reverse=True)
        return items

    async def upsert_account(
        self,
        *,
        uin: str,
        account: dict[str, Any],
        cookies: list[dict[str, Any]],
        enabled: bool = True,
        label: Optional[str] = None,
        iyuu_token: Optional[str] = None,
        auth_status: Optional[dict[str, Any]] = None,
    ) -> dict[str, Any]:
        async with self._lock:
            existing = self._accounts.get(uin, {})
            resolved_label = (
                (label or "").strip()
                or str(account.get("nickname") or "").strip()
                or str(existing.get("label") or "").strip()
                or f"QQ {uin}"
            )
            resolved_iyuu = (
                iyuu_token.strip()
                if iyuu_token is not None
                else str(existing.get("iyuuToken") or "").strip()
            )
            prev_summary = existing.get("lastSummary")
            if isinstance(prev_summary, dict):
                # Clear stale authExpired from previous runs when fresh credentials are synced
                prev_summary = {
                    **prev_summary,
                    "authExpired": False,
                    "authExpiredActivities": [],
                }
            entry = {
                "uin": uin,
                "label": resolved_label,
                "enabled": enabled,
                "iyuuToken": resolved_iyuu,
                "updatedAt": now_shanghai_iso(),
                "account": account,
                "cookies": cookies,
                "authStatus": auth_status,
                "lastRunAt": existing.get("lastRunAt"),
                "lastSummary": prev_summary,
            }
            self._accounts[uin] = entry
            await self._write_json_atomic_async(self.accounts_path, self._accounts)
            return self.sanitize_account(entry)

    async def update_account_auth_status(
        self,
        uin: str,
        auth_status: dict[str, Any],
        *,
        account: Optional[dict[str, Any]] = None,
    ) -> Optional[dict[str, Any]]:
        async with self._lock:
            entry = self._accounts.get(uin)
            if entry is None:
                return None
            if account is not None:
                entry["account"] = account
            entry["authStatus"] = auth_status
            if isinstance(entry.get("lastSummary"), dict) and not auth_status.get("hasExpired"):
                entry["lastSummary"] = {
                    **entry["lastSummary"],
                    "authExpired": False,
                    "authExpiredActivities": [],
                }
            self._accounts[uin] = entry
            await self._write_json_atomic_async(self.accounts_path, self._accounts)
            return self.sanitize_account(entry)

    async def update_account_meta(
        self,
        uin: str,
        *,
        enabled: Optional[bool] = None,
        label: Optional[str] = None,
        iyuu_token: Optional[str] = None,
        exchange_priorities: Optional[dict[str, Any]] = None,
    ) -> Optional[dict[str, Any]]:
        async with self._lock:
            entry = self._accounts.get(uin)
            if entry is None:
                return None
            if enabled is not None:
                entry["enabled"] = bool(enabled)
            if label is not None and label.strip():
                entry["label"] = label.strip()
            if iyuu_token is not None:
                entry["iyuuToken"] = iyuu_token.strip()
            if exchange_priorities is not None:
                account = dict(entry.get("account") or {})
                cleaned: dict[str, list[dict[str, Any]]] = {}
                for act_id, raw_list in exchange_priorities.items():
                    if not isinstance(raw_list, list):
                        continue
                    items: list[dict[str, Any]] = []
                    for item in raw_list:
                        if not isinstance(item, dict):
                            continue
                        key = str(item.get("key") or "").strip()
                        if not key:
                            continue
                        items.append({"key": key, "enabled": item.get("enabled", True) is not False})
                    if items:
                        cleaned[str(act_id)] = items
                if cleaned:
                    account["exchangePriorities"] = cleaned
                else:
                    account.pop("exchangePriorities", None)
                entry["account"] = account
            entry["updatedAt"] = now_shanghai_iso()
            self._accounts[uin] = entry
            await self._write_json_atomic_async(self.accounts_path, self._accounts)
            return self.sanitize_account(entry)

    async def save_account_run_result(
        self,
        uin: str,
        *,
        cookies: list[dict[str, Any]],
        summary: dict[str, Any],
        auth_status: Optional[dict[str, Any]] = None,
        account: Optional[dict[str, Any]] = None,
    ) -> None:
        async with self._lock:
            entry = self._accounts.get(uin)
            if entry is None:
                return
            entry["cookies"] = cookies
            if account is not None:
                entry["account"] = account
            if auth_status is not None:
                entry["authStatus"] = auth_status
            entry["lastRunAt"] = summary.get("finishedAt") or now_shanghai_iso()
            entry["lastSummary"] = {
                "runId": summary.get("runId"),
                "startedAt": summary.get("startedAt"),
                "finishedAt": summary.get("finishedAt"),
                "totalSteps": summary.get("totalSteps", 0),
                "successCount": summary.get("successCount", 0),
                "alreadyClaimedCount": summary.get("alreadyClaimedCount", 0),
                "notQualifiedCount": summary.get("notQualifiedCount", 0),
                "errorCount": summary.get("errorCount", 0),
                "authExpired": bool(summary.get("authExpired")),
                "authExpiredActivities": list(summary.get("authExpiredActivities") or []),
                "rewards": list(summary.get("rewards") or []),
                "successDetails": list(summary.get("successDetails") or []),
            }
            self._accounts[uin] = entry
            await self._write_json_atomic_async(self.accounts_path, self._accounts)
            return None

    async def delete_account(self, uin: str) -> bool:
        async with self._lock:
            if uin not in self._accounts:
                return False
            del self._accounts[uin]
            await self._write_json_atomic_async(self.accounts_path, self._accounts)
            return True

    def get_history(self) -> list[dict[str, Any]]:
        return list(self._history)

    async def append_history(self, batch_record: dict[str, Any]) -> None:
        async with self._lock:
            self._history = [batch_record, *self._history][:60]
            await self._write_json_atomic_async(self.history_path, self._history)
