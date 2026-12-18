#!/usr/bin/env python3
"""Fills the App Store version of Waqtu (iPhone) or Waqtu for Mac and submits it to App Review.

Run by .github/workflows/store-submit.yml. Everything goes through the App Store Connect API and is idempotent: a rerun
updates what differs and skips what is already in place. STORE_PLATFORM picks the app: "ios" (apps/mobile/store) or
"mac" (apps/apple/store); see PLATFORMS.

Environment:
  STORE_PLATFORM                            "ios" (default) or "mac"
  ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH   App Store Connect API key (.p8 file path)
  BUILD_NUMBER                              CFBundleVersion of the build to submit (iOS: app.json ios.buildNumber;
                                            Mac: the newest processed build when unset)
  SCREENSHOTS_DIR                           unpacked screenshots artifact (screenshots-ios-iphone-pro-max / screenshots-mac)
  REVIEW_ACCOUNT_PASSWORD, REVIEW_CONTACT_PHONE
  SUBMIT                                    "true" submits the review submission; anything else stops before it
  RESUBMIT                                  Mac only: "true" withdraws the Mac version from review when a newer build
                                            is uploaded, then fills and submits it again with that build
  GITHUB_STEP_SUMMARY                       optional, the final state table goes there
"""

import hashlib
import os
import re
import sys
import tempfile
import time
from pathlib import Path

import jwt
import requests
from PIL import Image

API = "https://api.appstoreconnect.apple.com"
APPS = Path(__file__).resolve().parents[3]
# Per app: App Store Connect app id and platform, the folder with appstore/<locale folder>/*.txt and review_notes.txt,
# the screenshot display type, the demo account (None: no sign-in information), the subscription review screenshot and
# the introductory offer every subscription gets in each territory where it is sold (None: no offer).
PLATFORMS = {
    "ios": {
        "app_id": "6826628861",
        "asc_platform": "IOS",
        "store": APPS / "mobile" / "store",
        # 1320x2868 (6.9") screenshots go in the 6.7" set, the one App Store Connect requires for iPhone.
        "screenshot_type": "APP_IPHONE_67",
        "demo_account": "review@getwaqtu.com",
        "subscription_screenshots": ("en-23-circles.png", "en-06-settings.png", "en-01-*.png"),
        "intro_offer": None,
    },
    "mac": {
        "app_id": "6827054953",
        "asc_platform": "MAC_OS",
        "store": APPS / "apple" / "store",
        # 2880x1800 renders of the app (mas-screenshots.yml).
        "screenshot_type": "APP_DESKTOP",
        # The same review account as the phone app (Waqtu Premium, email sign-in limited to REVIEW_ACCOUNT_EMAILS);
        # the Mac app has the same small "App reviewer? Sign in with email" link under Settings > Account.
        "demo_account": "review@getwaqtu.com",
        "subscription_screenshots": ("review-premium-en.png",),
        # The Mac app needs Waqtu Premium, so new subscribers get a week free through StoreKit.
        "intro_offer": {"offerMode": "FREE_TRIAL", "duration": "ONE_WEEK", "numberOfPeriods": 1},
    },
}
PLATFORM = os.environ.get("STORE_PLATFORM", "ios")
if PLATFORM not in PLATFORMS:
    raise SystemExit(f"STORE_PLATFORM must be one of {sorted(PLATFORMS)}")
APP_ID = PLATFORMS[PLATFORM]["app_id"]
ASC_PLATFORM = PLATFORMS[PLATFORM]["asc_platform"]
STORE = PLATFORMS[PLATFORM]["store"]
SCREENSHOT_TYPE = PLATFORMS[PLATFORM]["screenshot_type"]
DEMO_ACCOUNT = PLATFORMS[PLATFORM]["demo_account"]
INTRO_OFFER = PLATFORMS[PLATFORM]["intro_offer"]
# store/appstore/<folder> -> App Store Connect locale; the first one is the primary locale.
LOCALES = {"id": "id", "en": "en-US"}
PRIMARY_LOCALE = "id"
COPYRIGHT = "2026 JoyoDigitama"
PRIMARY_CATEGORY = "LIFESTYLE"
SECONDARY_CATEGORY = "PRODUCTIVITY"
REVIEW_CONTACT = {
    "contactFirstName": "Dzulfikar",
    "contactLastName": "Ats Tsauri",
    "contactEmail": "dzulfikar.at@gmail.com",
}
# Halaqah videos (phone and Mac) are YouTube embeds of third-party channels played through the official YouTube player,
# which YouTube's terms allow; the apps also show third-party prayer-time methods. So the honest answer is "uses
# third-party content" (with the rights to do so), not "does not use".
CONTENT_RIGHTS = "USES_THIRD_PARTY_CONTENT"
# Age rating questionnaire, the same for both apps. Nothing objectionable; Circles let signed-in Premium users post text
# and voice notes to other members (user-generated content and messaging, moderated with report and block).
AGE_RATING = {
    "alcoholTobaccoOrDrugUseOrReferences": "NONE",
    "contests": "NONE",
    "gamblingSimulated": "NONE",
    "gunsOrOtherWeapons": "NONE",
    "horrorOrFearThemes": "NONE",
    "matureOrSuggestiveThemes": "NONE",
    "medicalOrTreatmentInformation": "NONE",
    "profanityOrCrudeHumor": "NONE",
    "sexualContentGraphicAndNudity": "NONE",
    "sexualContentOrNudity": "NONE",
    "violenceCartoonOrFantasy": "NONE",
    "violenceRealistic": "NONE",
    "violenceRealisticProlongedGraphicOrSadistic": "NONE",
    "gambling": False,
    "lootBox": False,
    "unrestrictedWebAccess": False,
    "advertising": False,
    "ageAssurance": False,
    "healthOrWellnessTopics": False,
    "parentalControls": False,
    "socialMedia": False,
    "userGeneratedContent": True,
    "messagingAndChat": True,
}
# Used only when a subscription or its group has no localization for a locale yet.
SUBSCRIPTION_TEXT = {
    "dat.waqtu.premium.monthly": {
        "id": ("JoyoSukmo Premium Bulanan", "Sinkron antarperangkat dan Lingkaran halaqah"),
        "en-US": ("JoyoSukmo Premium Monthly", "Sync across devices and halaqah Circles"),
    },
    "dat.waqtu.premium.yearly": {
        "id": ("JoyoSukmo Premium Tahunan", "Sinkron antarperangkat dan Lingkaran halaqah"),
        "en-US": ("JoyoSukmo Premium Yearly", "Sync across devices and halaqah Circles"),
    },
    "dat.waqtu.mac.premium.monthly": {
        "id": ("JoyoSukmo Premium Bulanan", "JoyoSukmo di Mac, sinkron dan Lingkaran"),
        "en-US": ("JoyoSukmo Premium Monthly", "JoyoSukmo on Mac, sync and Circles"),
    },
    "dat.waqtu.mac.premium.yearly": {
        "id": ("JoyoSukmo Premium Tahunan", "JoyoSukmo di Mac, sinkron dan Lingkaran"),
        "en-US": ("JoyoSukmo Premium Yearly", "JoyoSukmo on Mac, sync and Circles"),
    },
}
GROUP_NAME = "JoyoSukmo Premium"
EDITABLE_VERSION_STATES = {
    "PREPARE_FOR_SUBMISSION",
    "READY_FOR_REVIEW",
    "DEVELOPER_REJECTED",
    "REJECTED",
    "METADATA_REJECTED",
    "INVALID_BINARY",
}
SUBMITTED_VERSION_STATES = {"WAITING_FOR_REVIEW", "IN_REVIEW"}
# A canceled review submission passes through CANCELING; COMPLETE (or CANCELED) means it is out of review.
SUBMISSION_GONE_STATES = {"COMPLETE", "CANCELED"}

summary: list[str] = []


def log(message: str) -> None:
    print(message, flush=True)


def note(message: str) -> None:
    log(message)
    summary.append(message)


class AscError(Exception):
    def __init__(self, method: str, path: str, status: int, body: dict | str):
        self.status = status
        self.body = body
        errors = body.get("errors", []) if isinstance(body, dict) else []
        if errors:
            detail = "; ".join(
                f"{e.get('code')}: {e.get('title')} - {e.get('detail')}"
                + (f" {e['meta']}" if e.get("meta") else "")
                for e in errors
            )
        else:
            detail = str(body)[:2000]
        super().__init__(f"{method} {path} -> {status}: {detail}")


class Asc:
    def __init__(self) -> None:
        self.key_id = os.environ["ASC_KEY_ID"]
        self.issuer = os.environ["ASC_ISSUER_ID"]
        self.key = Path(os.environ["ASC_KEY_PATH"]).read_text()
        self.token = ""
        self.expires = 0.0
        self.http = requests.Session()

    def auth(self) -> str:
        now = time.time()
        if now > self.expires - 60:
            self.expires = now + 15 * 60
            self.token = jwt.encode(
                {"iss": self.issuer, "iat": int(now), "exp": int(self.expires), "aud": "appstoreconnect-v1"},
                self.key,
                algorithm="ES256",
                headers={"kid": self.key_id, "typ": "JWT"},
            )
        return self.token

    def request(self, method: str, path: str, body: dict | None = None, params: dict | None = None):
        url = path if path.startswith("http") else API + path
        for attempt in range(5):
            r = self.http.request(
                method,
                url,
                json=body,
                params=params,
                headers={"Authorization": f"Bearer {self.auth()}"},
                timeout=120,
            )
            if r.status_code in (429, 500, 502, 503, 504) and attempt < 4:
                time.sleep(5 * (attempt + 1))
                continue
            break
        if r.status_code >= 400:
            try:
                parsed = r.json()
            except ValueError:
                parsed = r.text
            raise AscError(method, path, r.status_code, parsed)
        return r.json() if r.content else None

    def get(self, path: str, **params):
        return self.request("GET", path, params=params or None)

    def get_or_none(self, path: str, **params):
        try:
            return self.get(path, **params)["data"]
        except AscError as e:
            if e.status == 404:
                return None
            raise

    def all(self, path: str, **params) -> list[dict]:
        params.setdefault("limit", 200)
        page = self.get(path, **params)
        items = list(page["data"])
        while page.get("links", {}).get("next"):
            page = self.get(page["links"]["next"])
            items += page["data"]
        return items

    def post(self, path: str, body: dict):
        return self.request("POST", path, body)

    def patch(self, path: str, body: dict):
        return self.request("PATCH", path, body)

    def delete(self, path: str):
        return self.request("DELETE", path)


def text(folder: str, name: str) -> str:
    return (STORE / "appstore" / folder / f"{name}.txt").read_text(encoding="utf-8").strip()


def ref(kind: str, id_: str) -> dict:
    return {"data": {"type": kind, "id": id_}}


def find_version(asc: Asc) -> dict:
    versions = asc.all(f"/v1/apps/{APP_ID}/appStoreVersions", **{"filter[platform]": ASC_PLATFORM})
    for v in versions:
        state = v["attributes"].get("appVersionState") or v["attributes"].get("appStoreState")
        if state in EDITABLE_VERSION_STATES | SUBMITTED_VERSION_STATES:
            return v
    raise SystemExit(
        "No App Store version in an editable state: "
        + ", ".join(f"{v['attributes']['versionString']}={v['attributes'].get('appVersionState')}" for v in versions)
    )


def version_state(v: dict) -> str:
    return v["attributes"].get("appVersionState") or v["attributes"].get("appStoreState")


def wait_for_build(asc: Asc, number: str, wait: bool) -> tuple[dict, str] | None:
    """The processed build with this CFBundleVersion and its marketing version; None when not ready and not waiting."""
    deadline = time.time() + 90 * 60
    while True:
        page = asc.get(
            "/v1/builds",
            **{
                "filter[app]": APP_ID,
                "filter[version]": number,
                "filter[preReleaseVersion.platform]": ASC_PLATFORM,
                "include": "preReleaseVersion",
                "limit": 5,
            },
        )
        if page["data"]:
            build = page["data"][0]
            pre = next(
                (i for i in page.get("included", []) if i["type"] == "preReleaseVersions"),
                None,
            )
            marketing = pre["attributes"]["version"] if pre else ""
            state = build["attributes"]["processingState"]
            log(f"Build {number} ({marketing}): {state}")
            if state == "VALID":
                return build, marketing
            if state in ("FAILED", "INVALID"):
                raise SystemExit(f"Build {number} is {state}")
        else:
            log(f"Build {number} not visible yet")
        if not wait:
            return None
        if time.time() > deadline:
            raise SystemExit(f"Build {number} did not finish processing within 90 minutes")
        time.sleep(60)


def latest_build_number(asc: Asc) -> str | None:
    """CFBundleVersion of the build uploaded last (the Mac build number comes from the release-mas.yml run)."""
    page = asc.get(
        "/v1/builds",
        **{"filter[app]": APP_ID, "filter[preReleaseVersion.platform]": ASC_PLATFORM, "sort": "-uploadedDate", "limit": 1},
    )
    return page["data"][0]["attributes"]["version"] if page["data"] else None


def attach_build(asc: Asc, version: dict, wait: bool) -> None:
    number = os.environ.get("BUILD_NUMBER") or latest_build_number(asc)
    if number is None:
        if wait:
            raise SystemExit("No build uploaded for this app yet")
        note("No build uploaded yet; not attached (dry run)")
        return
    found = wait_for_build(asc, number, wait)
    if found is None:
        note(f"Build {number} is not processed yet; not attached (dry run)")
        return
    build, marketing = found
    vid = version["id"]
    if marketing and version["attributes"]["versionString"] != marketing:
        asc.patch(
            f"/v1/appStoreVersions/{vid}",
            {"data": {"type": "appStoreVersions", "id": vid, "attributes": {"versionString": marketing}}},
        )
        note(f"Version string set to {marketing} to match build {number}")
    if build["attributes"].get("usesNonExemptEncryption") is None:
        asc.patch(
            f"/v1/builds/{build['id']}",
            {"data": {"type": "builds", "id": build["id"], "attributes": {"usesNonExemptEncryption": False}}},
        )
        log("Export compliance: build marked as not using non-exempt encryption")
    current = asc.get_or_none(f"/v1/appStoreVersions/{vid}/build")
    if not current or current["id"] != build["id"]:
        asc.patch(f"/v1/appStoreVersions/{vid}/relationships/build", ref("builds", build["id"]))
    note(f"Build: {marketing} ({number})")


def update_version_attributes(asc: Asc, vid: str) -> None:
    asc.patch(
        f"/v1/appStoreVersions/{vid}",
        {"data": {"type": "appStoreVersions", "id": vid, "attributes": {"copyright": COPYRIGHT}}},
    )
    try:
        asc.patch(
            f"/v1/appStoreVersions/{vid}",
            {"data": {"type": "appStoreVersions", "id": vid, "attributes": {"usesIdfa": False}}},
        )
    except AscError as e:
        # Apple moved the advertising identifier question into App Privacy; the attribute may be read-only now.
        log(f"usesIdfa not settable (covered by App Privacy): {e}")


def editable_app_info(asc: Asc) -> dict:
    infos = asc.all(f"/v1/apps/{APP_ID}/appInfos")
    live = {"READY_FOR_DISTRIBUTION", "READY_FOR_SALE", "REPLACED_WITH_NEW_INFO"}
    for info in infos:
        state = info["attributes"].get("state") or info["attributes"].get("appStoreState")
        if state not in live:
            return info
    return infos[0]


def upsert_localizations(asc: Asc, list_path: str, kind: str, parent: str, parent_kind: str, wanted: dict) -> dict:
    """wanted: locale -> attributes. Returns locale -> localization id."""
    existing = {loc["attributes"]["locale"]: loc for loc in asc.all(list_path)}
    ids = {}
    for locale, attributes in wanted.items():
        if locale in existing:
            loc = existing[locale]
            changed = {k: v for k, v in attributes.items() if loc["attributes"].get(k) != v}
            if changed:
                asc.patch(f"/v1/{kind}/{loc['id']}", {"data": {"type": kind, "id": loc["id"], "attributes": changed}})
                log(f"{kind} {locale}: updated {', '.join(sorted(changed))}")
            ids[locale] = loc["id"]
        else:
            created = asc.post(
                f"/v1/{kind}",
                {
                    "data": {
                        "type": kind,
                        "attributes": {"locale": locale, **attributes},
                        "relationships": {parent: ref(parent_kind, parent_id_of(list_path))},
                    }
                },
            )
            log(f"{kind} {locale}: created")
            ids[locale] = created["data"]["id"]
    return ids


def parent_id_of(list_path: str) -> str:
    # /v1/<parents>/<id>/<children>
    return list_path.strip("/").split("/")[2]


def update_app_info(asc: Asc, info: dict) -> None:
    upsert_localizations(
        asc,
        f"/v1/appInfos/{info['id']}/appInfoLocalizations",
        "appInfoLocalizations",
        "appInfo",
        "appInfos",
        {
            locale: {
                "name": text(folder, "name"),
                "subtitle": text(folder, "subtitle"),
                "privacyPolicyUrl": text(folder, "privacy_url"),
            }
            for folder, locale in LOCALES.items()
        },
    )
    asc.patch(
        f"/v1/apps/{APP_ID}",
        {
            "data": {
                "type": "apps",
                "id": APP_ID,
                "attributes": {"primaryLocale": PRIMARY_LOCALE, "contentRightsDeclaration": CONTENT_RIGHTS},
            }
        },
    )
    asc.patch(
        f"/v1/appInfos/{info['id']}",
        {
            "data": {
                "type": "appInfos",
                "id": info["id"],
                "relationships": {
                    "primaryCategory": ref("appCategories", PRIMARY_CATEGORY),
                    "secondaryCategory": ref("appCategories", SECONDARY_CATEGORY),
                },
            }
        },
    )
    note(f"App info: primary locale {PRIMARY_LOCALE}, {PRIMARY_CATEGORY}/{SECONDARY_CATEGORY}, {CONTENT_RIGHTS}")

    declaration = asc.get_or_none(f"/v1/appInfos/{info['id']}/ageRatingDeclaration")
    if declaration is None:
        raise SystemExit("App info has no age rating declaration")
    asc.patch(
        f"/v1/ageRatingDeclarations/{declaration['id']}",
        {"data": {"type": "ageRatingDeclarations", "id": declaration["id"], "attributes": AGE_RATING}},
    )
    info = asc.get(f"/v1/appInfos/{info['id']}")["data"]
    note(f"Age rating: {info['attributes'].get('appStoreAgeRating')}")


def update_version_localizations(asc: Asc, vid: str) -> dict:
    return upsert_localizations(
        asc,
        f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations",
        "appStoreVersionLocalizations",
        "appStoreVersion",
        "appStoreVersions",
        {
            locale: {
                "description": text(folder, "description"),
                "keywords": text(folder, "keywords"),
                "promotionalText": text(folder, "promotional_text"),
                "supportUrl": text(folder, "support_url"),
                "marketingUrl": text(folder, "marketing_url"),
            }
            for folder, locale in LOCALES.items()
        },
    )


def screenshot_dir() -> Path:
    root = Path(os.environ["SCREENSHOTS_DIR"])
    hits = sorted(root.rglob("id-01-*.png"), key=lambda p: len(p.parts))
    hits = [p for p in hits if not any(part.startswith(("maestro-", "review")) for part in p.relative_to(root).parts)]
    if not hits:
        raise SystemExit(f"No store screenshots under {root}")
    return hits[0].parent


def flattened(src: Path, out_dir: Path) -> Path:
    """App Store Connect refuses images with an alpha channel; store an opaque RGB copy."""
    dest = out_dir / src.name
    with Image.open(src) as image:
        image.convert("RGB").save(dest, format="PNG", optimize=True)
    return dest


def md5(path: Path) -> str:
    return hashlib.md5(path.read_bytes()).hexdigest()


def upload_asset(asc: Asc, kind: str, relationship: str, parent_kind: str, parent_id: str, path: Path) -> str:
    data = path.read_bytes()
    created = asc.post(
        f"/v1/{kind}",
        {
            "data": {
                "type": kind,
                "attributes": {"fileName": path.name, "fileSize": len(data)},
                "relationships": {relationship: ref(parent_kind, parent_id)},
            }
        },
    )["data"]
    for op in created["attributes"]["uploadOperations"]:
        headers = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
        chunk = data[op["offset"] : op["offset"] + op["length"]]
        r = requests.request(op["method"], op["url"], data=chunk, headers=headers, timeout=300)
        r.raise_for_status()
    asc.patch(
        f"/v1/{kind}/{created['id']}",
        {
            "data": {
                "type": kind,
                "id": created["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()},
            }
        },
    )
    return created["id"]


def wait_for_assets(asc: Asc, kind: str, assets: dict) -> None:
    """Polls uploaded assets (id -> file name) until App Store Connect has processed all of them."""
    pending = dict(assets)
    deadline = time.time() + 30 * 60
    last = None
    while pending:
        states = {}
        for id_, name in list(pending.items()):
            state = asc.get(f"/v1/{kind}/{id_}")["data"]["attributes"].get("assetDeliveryState") or {}
            if state.get("state") == "COMPLETE":
                del pending[id_]
            elif state.get("state") == "FAILED":
                raise SystemExit(f"{kind} {name} failed: {state.get('errors')}")
            else:
                states[name] = state.get("state")
        if not pending:
            return
        if states != last:
            log(f"{kind}: processing {states}")
            last = states
        if time.time() > deadline:
            raise SystemExit(f"{kind} not processed within 30 minutes: {sorted(pending.values())}")
        time.sleep(30)


def update_screenshots(asc: Asc, localization_ids: dict) -> None:
    source = screenshot_dir()
    uploaded = {}
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for folder, locale in LOCALES.items():
            files = [flattened(p, tmp_dir) for p in sorted(source.glob(f"{folder}-[0-9][0-9]-*.png"))][:10]
            if not files:
                raise SystemExit(f"No {folder} screenshots in {source}")
            lid = localization_ids[locale]
            sets = asc.all(f"/v1/appStoreVersionLocalizations/{lid}/appScreenshotSets")
            shot_set = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == SCREENSHOT_TYPE), None)
            if shot_set is None:
                shot_set = asc.post(
                    "/v1/appScreenshotSets",
                    {
                        "data": {
                            "type": "appScreenshotSets",
                            "attributes": {"screenshotDisplayType": SCREENSHOT_TYPE},
                            "relationships": {"appStoreVersionLocalization": ref("appStoreVersionLocalizations", lid)},
                        }
                    },
                )["data"]
            current = asc.all(f"/v1/appScreenshotSets/{shot_set['id']}/appScreenshots")
            current_sums = [s["attributes"].get("sourceFileChecksum") for s in current]
            states = {(s["attributes"].get("assetDeliveryState") or {}).get("state") for s in current}
            if current_sums == [md5(f) for f in files] and states <= {"COMPLETE", "UPLOAD_COMPLETE"}:
                uploaded.update({s["id"]: s["attributes"].get("fileName") for s in current})
                note(f"Screenshots {locale}: {len(files)} already in place")
                continue
            for shot in current:
                asc.delete(f"/v1/appScreenshots/{shot['id']}")
            for f in files:
                id_ = upload_asset(asc, "appScreenshots", "appScreenshotSet", "appScreenshotSets", shot_set["id"], f)
                uploaded[id_] = f"{locale}/{f.name}"
            note(f"Screenshots {locale}: uploaded {len(files)} ({', '.join(f.name for f in files)})")
    wait_for_assets(asc, "appScreenshots", uploaded)


def update_review_detail(asc: Asc, vid: str) -> None:
    notes = (STORE / "appstore" / "review_notes.txt").read_text(encoding="utf-8").strip()
    attributes = {
        **REVIEW_CONTACT,
        "contactPhone": os.environ["REVIEW_CONTACT_PHONE"].strip(),
        "demoAccountRequired": DEMO_ACCOUNT is not None,
        "demoAccountName": DEMO_ACCOUNT or "",
        "demoAccountPassword": os.environ["REVIEW_ACCOUNT_PASSWORD"] if DEMO_ACCOUNT else "",
        "notes": notes,
    }
    detail = asc.get_or_none(f"/v1/appStoreVersions/{vid}/appStoreReviewDetail")
    if detail:
        asc.patch(
            f"/v1/appStoreReviewDetails/{detail['id']}",
            {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": attributes}},
        )
    else:
        asc.post(
            "/v1/appStoreReviewDetails",
            {
                "data": {
                    "type": "appStoreReviewDetails",
                    "attributes": attributes,
                    "relationships": {"appStoreVersion": ref("appStoreVersions", vid)},
                }
            },
        )
    note(f"App Review information: contact {REVIEW_CONTACT['contactEmail']}, demo account {DEMO_ACCOUNT or 'none'}")


def ensure_free(asc: Asc) -> None:
    schedule = asc.get_or_none(f"/v1/apps/{APP_ID}/appPriceSchedule")
    if schedule:
        # An app that never had a price answers with a schedule object whose manual prices do not exist (404).
        try:
            prices = asc.get(f"/v1/appPriceSchedules/{schedule['id']}/manualPrices", include="appPricePoint", limit=50)
        except AscError as e:
            if e.status != 404:
                raise
            prices = {}
        points = [i for i in prices.get("included", []) if i["type"] == "appPricePoints"]
        if points and all(float(p["attributes"]["customerPrice"]) == 0 for p in points):
            note("Price: free (already set)")
            return
    points = asc.all(f"/v1/apps/{APP_ID}/appPricePoints", **{"filter[territory]": "USA"})
    free = next(p for p in points if float(p["attributes"]["customerPrice"]) == 0)
    asc.post(
        "/v1/appPriceSchedules",
        {
            "data": {
                "type": "appPriceSchedules",
                "relationships": {
                    "app": ref("apps", APP_ID),
                    "baseTerritory": ref("territories", "USA"),
                    "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]},
                },
            },
            "included": [
                {
                    "type": "appPrices",
                    "id": "${free}",
                    "attributes": {"startDate": None},
                    "relationships": {"appPricePoint": ref("appPricePoints", free["id"])},
                }
            ],
        },
    )
    note("Price: set to free")


def ensure_availability(asc: Asc) -> None:
    availability = asc.get_or_none(f"/v1/apps/{APP_ID}/appAvailabilityV2")
    if availability:
        available = asc.all(
            f"/v2/appAvailabilities/{availability['id']}/territoryAvailabilities", **{"fields[territoryAvailabilities]": "available"}
        )
        count = sum(1 for t in available if t["attributes"].get("available"))
        note(f"Availability: {count} territories (already set)")
        return
    territories = asc.all("/v1/territories")
    asc.post(
        "/v2/appAvailabilities",
        {
            "data": {
                "type": "appAvailabilities",
                "attributes": {"availableInNewTerritories": True},
                "relationships": {
                    "app": ref("apps", APP_ID),
                    "territoryAvailabilities": {
                        "data": [{"type": "territoryAvailabilities", "id": f"${{{t['id']}}}"} for t in territories]
                    },
                },
            },
            "included": [
                {
                    "type": "territoryAvailabilities",
                    "id": f"${{{t['id']}}}",
                    "attributes": {"available": True},
                    "relationships": {"territory": ref("territories", t["id"])},
                }
                for t in territories
            ],
        },
    )
    note(f"Availability: set to all {len(territories)} territories")


def subscription_screenshot() -> Path:
    root = Path(os.environ["SCREENSHOTS_DIR"])
    for pattern in PLATFORMS[PLATFORM]["subscription_screenshots"]:
        hits = sorted(root.rglob(pattern), key=lambda p: ("light" not in p.parts, len(p.parts)))
        hits = [p for p in hits if not any(part.startswith("maestro-") for part in p.parts)]
        if hits:
            return hits[0]
    raise SystemExit("No screenshot for the subscription review")


def territory_of(item: dict) -> str | None:
    data = ((item.get("relationships") or {}).get("territory") or {}).get("data")
    return data["id"] if data else None


def intro_offers(asc: Asc, sid: str) -> dict[str, list[dict]]:
    """Territory id -> the subscription's introductory offers there."""
    offers: dict[str, list[dict]] = {}
    for offer in asc.all(f"/v1/subscriptions/{sid}/introductoryOffers", include="territory"):
        territory = territory_of(offer)
        if territory:
            offers.setdefault(territory, []).append(offer)
    return offers


def offer_label(attributes: dict) -> str:
    return f"{attributes.get('offerMode')} {attributes.get('duration')} x{attributes.get('numberOfPeriods')}"


def is_intro_offer(offer: dict) -> bool:
    return all(offer["attributes"].get(k) == v for k, v in INTRO_OFFER.items())


def ensure_intro_offer(asc: Asc, sid: str, product: str, strict: bool) -> None:
    """Creates INTRO_OFFER in every territory where the subscription is available and priced and has none yet.

    strict: stop the run when some territory could not get it (rerunning fills the gaps)."""
    availability = asc.get_or_none(f"/v1/subscriptions/{sid}/subscriptionAvailability")
    available = (
        {t["id"] for t in asc.all(f"/v1/subscriptionAvailabilities/{availability['id']}/availableTerritories")}
        if availability
        else set()
    )
    priced = {t for p in asc.all(f"/v1/subscriptions/{sid}/prices", include="territory") if (t := territory_of(p))}
    wanted = available & priced
    if available - priced:
        log(f"{product}: no price in {', '.join(sorted(available - priced))}; no introductory offer there")
    offers = intro_offers(asc, sid)
    other = sorted(t for t in wanted if t in offers and not any(is_intro_offer(o) for o in offers[t]))
    missing = sorted(t for t in wanted if t not in offers)
    created, failed = 0, []
    for territory in missing:
        try:
            asc.post(
                "/v1/subscriptionIntroductoryOffers",
                {
                    "data": {
                        "type": "subscriptionIntroductoryOffers",
                        "attributes": INTRO_OFFER,
                        "relationships": {
                            "subscription": ref("subscriptions", sid),
                            "territory": ref("territories", territory),
                        },
                    }
                },
            )
            created += 1
        except AscError as e:
            failed.append(f"{territory}: {e}")
            if created == 0 and len(failed) >= 3:
                # The same refusal everywhere (for example while the subscription is locked in review).
                break
    have = len(wanted) - len(missing) - len(other) + created
    note(
        f"{product}: introductory offer {offer_label(INTRO_OFFER)} in {have} of {len(wanted)} territories"
        f" ({created} created now)"
    )
    if other:
        note(f"::warning::{product}: a different introductory offer in {', '.join(other)}; left as is")
    if failed:
        for line in failed[:3]:
            note(f"{product}: introductory offer not created in {line}")
        if len(failed) > 3:
            note(f"{product}: ... and {len(failed) - 3} more territories")
        if strict:
            raise SystemExit(f"{product}: introductory offer missing in {len(missing) - created} territories")


def prepare_subscriptions(asc: Asc) -> list[dict]:
    """Completes the subscriptions' metadata. Returns [{'group'|'subscription': ..., ...}] for the summary."""
    groups = asc.all(f"/v1/apps/{APP_ID}/subscriptionGroups")
    if not groups:
        raise SystemExit("The app has no subscription group")
    result = []
    with tempfile.TemporaryDirectory() as tmp:
        shot = flattened(subscription_screenshot(), Path(tmp))
        for group in groups:
            gid = group["id"]
            existing = {l["attributes"]["locale"] for l in asc.all(f"/v1/subscriptionGroups/{gid}/subscriptionGroupLocalizations")}
            for locale in LOCALES.values():
                if locale not in existing:
                    asc.post(
                        "/v1/subscriptionGroupLocalizations",
                        {
                            "data": {
                                "type": "subscriptionGroupLocalizations",
                                "attributes": {"locale": locale, "name": GROUP_NAME},
                                "relationships": {"subscriptionGroup": ref("subscriptionGroups", gid)},
                            }
                        },
                    )
                    log(f"Group {group['attributes']['referenceName']}: localization {locale} created")
            result.append({"kind": "group", "id": gid, "name": group["attributes"]["referenceName"]})
            for sub in asc.all(f"/v1/subscriptionGroups/{gid}/subscriptions"):
                sid = sub["id"]
                product = sub["attributes"]["productId"]
                locs = {l["attributes"]["locale"] for l in asc.all(f"/v1/subscriptions/{sid}/subscriptionLocalizations")}
                for locale in LOCALES.values():
                    if locale in locs:
                        continue
                    name, description = SUBSCRIPTION_TEXT.get(product, {}).get(
                        locale, (GROUP_NAME, "Sync across devices and halaqah Circles")
                    )
                    asc.post(
                        "/v1/subscriptionLocalizations",
                        {
                            "data": {
                                "type": "subscriptionLocalizations",
                                "attributes": {"locale": locale, "name": name, "description": description},
                                "relationships": {"subscription": ref("subscriptions", sid)},
                            }
                        },
                    )
                    log(f"{product}: localization {locale} created")
                screenshot = asc.get_or_none(f"/v1/subscriptions/{sid}/appStoreReviewScreenshot")
                editable = sub["attributes"]["state"] in ("MISSING_METADATA", "READY_TO_SUBMIT", "DEVELOPER_ACTION_NEEDED", "REJECTED")
                if screenshot and editable and screenshot["attributes"].get("sourceFileChecksum") != md5(shot):
                    try:
                        asc.delete(f"/v1/subscriptionAppStoreReviewScreenshots/{screenshot['id']}")
                        log(f"{product}: outdated review screenshot removed")
                        screenshot = None
                    except AscError as e:
                        # Locked while the subscription sits in a draft review submission.
                        log(f"{product}: review screenshot kept ({e.status}: cannot replace it now)")
                if not screenshot:
                    id_ = upload_asset(
                        asc, "subscriptionAppStoreReviewScreenshots", "subscription", "subscriptions", sid, shot
                    )
                    wait_for_assets(asc, "subscriptionAppStoreReviewScreenshots", {id_: shot.name})
                    log(f"{product}: review screenshot uploaded ({shot.name})")
                if not asc.get_or_none(f"/v1/subscriptions/{sid}/subscriptionAvailability"):
                    territories = asc.all("/v1/territories")
                    asc.post(
                        "/v1/subscriptionAvailabilities",
                        {
                            "data": {
                                "type": "subscriptionAvailabilities",
                                "attributes": {"availableInNewTerritories": True},
                                "relationships": {
                                    "subscription": ref("subscriptions", sid),
                                    "availableTerritories": {
                                        "data": [{"type": "territories", "id": t["id"]} for t in territories]
                                    },
                                },
                            }
                        },
                    )
                    log(f"{product}: available in all {len(territories)} territories")
                prices = asc.get(f"/v1/subscriptions/{sid}/prices", limit=1)
                if not prices["data"]:
                    log(f"::warning::{product} has no price; set it in App Store Connect")
                if INTRO_OFFER:
                    ensure_intro_offer(asc, sid, product, strict=True)
                state = asc.get(f"/v1/subscriptions/{sid}")["data"]["attributes"]["state"]
                note(f"Subscription {product}: {state}")
                result.append({"kind": "subscription", "id": sid, "name": product, "state": state})
    return result


def draft_version(asc: Asc, path: str, create_kind: str, parent: str, parent_kind: str, parent_id: str) -> dict | None:
    """The PREPARE_FOR_SUBMISSION / READY_FOR_REVIEW version of a subscription or group, created when missing."""
    try:
        versions = asc.all(path)
    except AscError as e:
        log(f"{path}: {e}")
        versions = []
    for v in versions:
        if v["attributes"].get("state") in ("PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW"):
            return v
    if any(v["attributes"].get("state") in ("WAITING_FOR_REVIEW", "IN_REVIEW", "APPROVED", "ACCEPTED") for v in versions):
        return None
    if versions:
        log(f"{path}: " + ", ".join(f"{v['id']}={v['attributes'].get('state')}" for v in versions))
    try:
        created = asc.post(
            f"/v1/{create_kind}",
            {"data": {"type": create_kind, "relationships": {parent: ref(parent_kind, parent_id)}}},
        )["data"]
    except AscError as e:
        # A review submission that was canceled leaves its version "in flight"; it goes into the next submission.
        inflight = re.search(r"inflight version with id '([^']+)'", str(e))
        if e.status != 409 or not inflight:
            raise
        log(f"{create_kind}: reusing in-flight {inflight.group(1)} for {parent_kind} {parent_id}")
        return {"type": create_kind, "id": inflight.group(1), "attributes": {}}
    log(f"{create_kind}: created {created['id']} for {parent_kind} {parent_id}")
    return created


def review_submission(asc: Asc, version: dict, products: list[dict], submit: bool) -> None:
    vid = version["id"]
    open_submissions = asc.all(
        "/v1/reviewSubmissions",
        **{
            "filter[app]": APP_ID,
            "filter[platform]": ASC_PLATFORM,
            "filter[state]": "READY_FOR_REVIEW,WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES",
        },
    )
    for s in open_submissions:
        log(f"Open review submission {s['id']}: {s['attributes']['state']}")
    if any(s["attributes"]["state"] in ("WAITING_FOR_REVIEW", "IN_REVIEW") for s in open_submissions):
        note("Already submitted; nothing to do")
        return
    draft = next((s for s in open_submissions if s["attributes"]["state"] in ("READY_FOR_REVIEW", "UNRESOLVED_ISSUES")), None)
    if draft is None:
        draft = asc.post(
            "/v1/reviewSubmissions",
            {"data": {"type": "reviewSubmissions", "attributes": {"platform": ASC_PLATFORM}, "relationships": {"app": ref("apps", APP_ID)}}},
        )["data"]
        log(f"Review submission {draft['id']} created")
    rid = draft["id"]
    items = asc.all(
        f"/v1/reviewSubmissions/{rid}/items",
        include="appStoreVersion,subscriptionVersion,subscriptionGroupVersion",
    )
    present = set()
    for item in items:
        for rel, value in (item.get("relationships") or {}).items():
            data = (value or {}).get("data")
            if data:
                present.add((data["type"], data["id"]))

    def add(kind: str, id_: str, rel: str, label: str) -> bool:
        if (kind, id_) in present:
            log(f"Review item {label}: already in the submission")
            return True
        try:
            asc.post(
                "/v1/reviewSubmissionItems",
                {
                    "data": {
                        "type": "reviewSubmissionItems",
                        "relationships": {"reviewSubmission": ref("reviewSubmissions", rid), rel: ref(kind, id_)},
                    }
                },
            )
            log(f"Review item {label}: added")
            return True
        except AscError as e:
            note(f"Review item {label}: NOT added: {e}")
            return False

    ok = add("appStoreVersions", vid, "appStoreVersion", f"version {version['attributes']['versionString']}")
    for p in products:
        group = p["kind"] == "group"
        if not group and p["state"] in ("WAITING_FOR_REVIEW", "IN_REVIEW", "APPROVED"):
            continue
        kind, rel, parent_kind = (
            ("subscriptionGroupVersions", "subscriptionGroupVersion", "subscriptionGroups")
            if group
            else ("subscriptionVersions", "subscriptionVersion", "subscriptions")
        )
        parent = "subscriptionGroup" if group else "subscription"
        label = f"{'group' if group else 'subscription'} {p['name']}"
        try:
            draft_v = draft_version(asc, f"/v1/{parent_kind}/{p['id']}/versions", kind, parent, parent_kind, p["id"])
            added = draft_v is None or add(kind, draft_v["id"], rel, label)
        except AscError as e:
            note(f"Review item {label}: no draft version: {e}")
            added = False
        # The group's localizations travel with its subscriptions, so only the subscriptions are required.
        if not group:
            ok = added and ok
    if not ok:
        raise SystemExit("Some items could not be added to the review submission; not submitting")
    if not submit:
        note(f"Review submission {rid} is ready (draft); submit=false, so it was not submitted")
        return
    asc.patch(
        f"/v1/reviewSubmissions/{rid}",
        {"data": {"type": "reviewSubmissions", "id": rid, "attributes": {"submitted": True}}},
    )
    note(f"Review submission {rid} submitted")


def app_subscriptions(asc: Asc) -> list[dict]:
    return [
        sub
        for group in asc.all(f"/v1/apps/{APP_ID}/subscriptionGroups")
        for sub in asc.all(f"/v1/subscriptionGroups/{group['id']}/subscriptions")
    ]


def withdraw_for_new_build(asc: Asc, version: dict) -> dict:
    """RESUBMIT: cancels the app's review submission when a newer build than the one in review is uploaded and
    processed, and waits until the version and its subscriptions can be edited again. Returns the version."""
    vid = version["id"]
    current = asc.get_or_none(f"/v1/appStoreVersions/{vid}/build")
    current_number = current["attributes"]["version"] if current else None
    number = os.environ.get("BUILD_NUMBER") or latest_build_number(asc)
    if number is None or number == current_number:
        note(f"Resubmit: build {current_number} is the newest and already in review; nothing withdrawn")
        return version
    # Leave review only once the replacement build is ready.
    wait_for_build(asc, number, wait=True)
    submissions = asc.all(
        "/v1/reviewSubmissions",
        **{
            "filter[app]": APP_ID,
            "filter[platform]": ASC_PLATFORM,
            "filter[state]": "WAITING_FOR_REVIEW,IN_REVIEW",
            "include": "app",
        },
    )
    if not submissions:
        raise SystemExit(f"Version is {version_state(version)} but no review submission of app {APP_ID} is in review")
    for s in submissions:
        app = ((s.get("relationships") or {}).get("app") or {}).get("data") or {}
        if app.get("id") != APP_ID or s["attributes"].get("platform") != ASC_PLATFORM:
            raise SystemExit(f"Review submission {s['id']} is not one of app {APP_ID} ({ASC_PLATFORM}); not canceling")
    for s in submissions:
        asc.patch(
            f"/v1/reviewSubmissions/{s['id']}",
            {"data": {"type": "reviewSubmissions", "id": s["id"], "attributes": {"canceled": True}}},
        )
        note(f"Resubmit: review submission {s['id']} ({s['attributes']['state']}) canceled to replace build {current_number} with {number}")
    deadline = time.time() + 30 * 60
    while True:
        states = [asc.get(f"/v1/reviewSubmissions/{s['id']}")["data"]["attributes"]["state"] for s in submissions]
        version = asc.get(f"/v1/appStoreVersions/{vid}")["data"]
        subscriptions = {s["attributes"]["productId"]: s["attributes"]["state"] for s in app_subscriptions(asc)}
        log(f"Resubmit: submissions {states}, version {version_state(version)}, subscriptions {subscriptions}")
        if (
            all(state in SUBMISSION_GONE_STATES for state in states)
            and version_state(version) in EDITABLE_VERSION_STATES
            and not any(state in SUBMITTED_VERSION_STATES for state in subscriptions.values())
        ):
            note(f"Resubmit: out of review (version {version_state(version)}, subscriptions {subscriptions})")
            return version
        if time.time() > deadline:
            raise SystemExit("The canceled review submission did not finish canceling within 30 minutes")
        time.sleep(20)


def final_state(asc: Asc, vid: str) -> None:
    page = asc.get(f"/v1/appStoreVersions/{vid}", include="build")
    version = page["data"]["attributes"]
    build = next((i for i in page.get("included", []) if i["type"] == "builds"), None)
    note(
        f"Final: version {version['versionString']} appVersionState={version.get('appVersionState')}"
        f" appStoreState={version.get('appStoreState')} build {build['attributes']['version'] if build else 'none'}"
    )
    for s in asc.all("/v1/reviewSubmissions", **{"filter[app]": APP_ID, "filter[platform]": ASC_PLATFORM})[:5]:
        line = f"Final: review submission {s['id']} {s['attributes']['state']} submitted {s['attributes'].get('submittedDate')}"
        if s["attributes"]["state"] not in SUBMISSION_GONE_STATES:
            items = asc.all(
                f"/v1/reviewSubmissions/{s['id']}/items",
                include="appStoreVersion,subscriptionVersion,subscriptionGroupVersion",
            )
            kinds = [
                rel for item in items for rel, value in (item.get("relationships") or {}).items() if (value or {}).get("data")
            ]
            line += f" items {', '.join(sorted(kinds)) or 'none'}"
        note(line)
    for sub in app_subscriptions(asc):
        offers = intro_offers(asc, sub["id"])
        line = f"Final: subscription {sub['attributes']['productId']} {sub['attributes']['state']}"
        if offers:
            sample = next(iter(offers.values()))[0]["attributes"]
            kinds = {offer_label(o["attributes"]) for territory in offers.values() for o in territory}
            line += (
                f"; introductory offers in {len(offers)} territories ({', '.join(sorted(kinds))}),"
                f" e.g. {offer_label(sample)} start {sample.get('startDate')} end {sample.get('endDate')}"
            )
        else:
            line += "; no introductory offer"
        note(line)


def main() -> None:
    submit = os.environ.get("SUBMIT", "false") == "true"
    resubmit = os.environ.get("RESUBMIT", "false") == "true"
    if resubmit and (PLATFORM != "mac" or not submit):
        raise SystemExit("RESUBMIT needs STORE_PLATFORM=mac and SUBMIT=true")
    asc = Asc()
    try:
        version = find_version(asc)
        if resubmit and version_state(version) in SUBMITTED_VERSION_STATES:
            version = withdraw_for_new_build(asc, version)
        vid = version["id"]
        note(f"App Store version {version['attributes']['versionString']}: {version_state(version)}")
        if version_state(version) in SUBMITTED_VERSION_STATES:
            note("Version is already submitted; not changing it")
            if INTRO_OFFER:
                # Offers are not part of the review; add any missing ones, reporting (not failing) a refusal.
                for sub in app_subscriptions(asc):
                    ensure_intro_offer(asc, sub["id"], sub["attributes"]["productId"], strict=False)
        else:
            attach_build(asc, version, wait=submit)
            update_version_attributes(asc, vid)
            info = editable_app_info(asc)
            update_app_info(asc, info)
            localization_ids = update_version_localizations(asc, vid)
            update_screenshots(asc, localization_ids)
            update_review_detail(asc, vid)
            ensure_free(asc)
            ensure_availability(asc)
            products = prepare_subscriptions(asc)
            review_submission(asc, version, products, submit)
        final_state(asc, vid)
    except AscError as e:
        note(f"ERROR {e}")
        raise SystemExit(1)
    finally:
        out = os.environ.get("GITHUB_STEP_SUMMARY")
        if out:
            with open(out, "a", encoding="utf-8") as f:
                f.write("## App Store\n\n" + "\n".join(f"- {line}" for line in summary) + "\n")


if __name__ == "__main__":
    sys.exit(main())
