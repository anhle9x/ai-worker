"""Why a person waits: the plugin's counts per reason pass the input filter, the board names the most pressing one, older sends change nothing.
Vì sao một người đang chờ: số đếm theo lý do của plugin qua được bộ lọc đầu vào, bảng nêu lý do gấp nhất, lần gửi cũ không đổi gì."""
import importlib.util
import json
import os
import tempfile
import unittest
from unittest import mock

# the shared test setup (data folders, keys, time zone) comes first, before any board module is loaded
# phần dựng chung của các bài kiểm (thư mục dữ liệu, khoá, múi giờ) đi trước, trước khi nạp module nào của bảng
import test_webhook as tw  # noqa: E402
from board import devices, pages, security, views  # noqa: E402

NOW = tw.NOW


def send(device: str, name: str, minutes_ago: float = 0, **fields) -> dict:
    base = {"v": 1, "device": device, "name": name, "account": name.lower() + "@example.com", "updatedAt": int((NOW - minutes_ago * 60) * 1000),
            "openSessions": 1, "working": 0, "waiting": 1, "pluginVersion": "0.54.0"}
    return dict(base, **fields)


def person(*sends) -> dict:
    return devices.group_by_person([devices.clean_payload(s, NOW) for s in sends], NOW)[0]


class InputFilter(unittest.TestCase):
    def test_known_reasons_are_kept_as_counts_and_anything_else_is_dropped(self):
        clean = devices.clean_payload(send("device-w1", "An", waitingFor={"auth": 1, "permission": 2, "lunch": 3, "question": "x", "prompt": "secret"}), NOW)
        self.assertEqual(clean["waitingFor"], {"auth": 1, "permission": 2})
        self.assertNotIn("secret", json.dumps(clean))

    def test_a_send_without_reasons_cleans_to_what_it_did_before(self):
        # an older plugin, or one with nobody waiting: no key at all, so the stored record is the same bytes as before
        # plugin cũ, hay không ai đang chờ: không có khoá nào, nên bản ghi lưu lại đúng từng byte như trước
        for extra in ({}, {"waitingFor": {}}, {"waitingFor": "auth"}, {"waitingFor": {"lunch": 1}}):
            with self.subTest(extra=extra):
                self.assertNotIn("waitingFor", devices.clean_payload(send("device-w1", "An", **extra), NOW))

    def test_a_stored_record_keeps_its_reasons_when_cleaned_again(self):
        clean = devices.clean_payload(send("device-w1", "An", waitingFor={"question": 1}), NOW)
        self.assertEqual(devices._clean_again(dict(clean), NOW)["waitingFor"], {"question": 1})


class MostPressingReason(unittest.TestCase):
    def test_a_new_sign_in_comes_before_a_permission_before_a_question(self):
        self.assertEqual(devices.wait_reason_of(person(send("device-w1", "An", waiting=3, waitingFor={"question": 1, "permission": 1, "auth": 1}))), "auth")
        # one person, two computers: the reasons add up across them
        # một người, hai máy: lý do được cộng qua các máy
        both = person(send("device-w1", "An", waitingFor={"question": 1}), send("device-w2", "An", waitingFor={"permission": 1}))
        self.assertEqual((both["waitingFor"], devices.wait_reason_of(both)), ({"question": 1, "permission": 1}, "permission"))
        self.assertEqual(devices.wait_reason_of(person(send("device-w1", "An", waitingFor={"question": 1}))), "question")

    def test_no_reason_when_not_waiting_offline_or_not_said(self):
        self.assertIsNone(devices.wait_reason_of(person(send("device-w1", "An"))))
        self.assertIsNone(devices.wait_reason_of(person(send("device-w1", "An", waiting=0, working=1, waitingFor={"auth": 1}))))
        self.assertIsNone(devices.wait_reason_of(person(send("device-w1", "An", minutes_ago=24 * 60, waitingFor={"auth": 1}))))

    def test_a_connector_report_gives_no_reason(self):
        r = person({"v": 1, "device": "device-wc", "name": "Tool", "account": "tool@example.com", "updatedAt": int(NOW * 1000),
                    "tools": {"codex": {"openSessions": 1, "working": 0, "waiting": 1}}, "waitingFor": {"auth": 1}})
        self.assertIsNone(devices.wait_reason_of(r))


class Board(unittest.TestCase):
    def setUp(self):
        for device, name, reasons in (("device-wa", "Auth Wait", {"auth": 1}), ("device-wp", "Perm Wait", {"permission": 1}), ("device-wo", "Old Wait", None)):
            devices.save_device(devices.clean_payload(send(device, name, **({"waitingFor": reasons} if reasons else {})), NOW))
            self.addCleanup(tw.drop_device, device)

    def rows(self, role):
        return {p["name"]: p for p in views.role_view(role, NOW)["people"] if p["name"].endswith(" Wait")}

    def test_every_role_gets_the_reason_and_an_old_plugin_none(self):
        for role in (security.ADMIN, security.VIEWER, security.WALL):
            with self.subTest(role=role):
                rows = self.rows(role)
                self.assertEqual({k: (p["status"], p["waitReason"]) for k, p in rows.items()},
                                 {"Auth Wait": ("waiting", "auth"), "Perm Wait": ("waiting", "permission"), "Old Wait": ("waiting", None)})

    def test_the_reason_shown_has_its_own_start_and_the_whole_wait_keeps_its_own(self):
        def at(minutes, waiting, reasons):
            now = NOW + minutes * 60
            devices.save_device(devices.clean_payload(dict(send("device-wq", "Two Wait", waiting=waiting, waitingFor=reasons), updatedAt=int(now * 1000)), now))
            p = next(p for p in views.role_view(security.WALL, now)["people"] if p["name"] == "Two Wait")
            return p["waitReason"], [None if p[k] is None else round((p[k] / 1000 - NOW) / 60) for k in ("waitReasonSince", "waitingSince")]
        self.addCleanup(tw.drop_device, "device-wq")
        self.assertEqual(at(0, 1, {"question": 1}), ("question", [0, 0]))
        self.assertEqual(at(24, 2, {"question": 1, "permission": 1}), ("permission", [24, 0]))
        self.assertEqual(at(26, 1, {"question": 1}), ("question", [0, 0]))
        self.assertEqual(at(30, 2, {"question": 1, "permission": 1}), ("permission", [30, 0]))
        self.assertEqual(at(31, 0, {}), (None, [None, None]))

    def test_the_menu_bar_reads_why_only_when_known(self):
        with mock.patch.object(pages.TV, "mini_settings", return_value={}):
            waiting = {p["name"]: p for p in pages.mini_state("tok", NOW)["waiting"] if p["name"].endswith(" Wait")}
        self.assertEqual(waiting["Auth Wait"]["why"], "auth")
        self.assertEqual(waiting["Perm Wait"]["why"], "permission")
        self.assertEqual(set(waiting["Old Wait"]), {"name", "since"})

    def test_the_text_board_names_the_reason_and_a_sign_in_in_red(self):
        b = pages.page_board("adm", NOW, security.ADMIN).decode()
        row = lambda name: b[b.index(name):][:b[b.index(name):].index("</tr>")]
        self.assertIn('<span class="error">Sign in again</span>', row("Auth Wait"))
        self.assertIn('<span class="waiting">Permission</span>', row("Perm Wait"))
        self.assertNotIn("Sign in again", row("Old Wait"))
        self.assertNotIn("Permission", row("Old Wait"))

    def test_the_words_have_vietnamese(self):
        import webhook_vi
        for word in ("Permission", "Question", "Sign in again"):
            self.assertIn(word, webhook_vi.VI)


class MenuBarNotification(unittest.TestCase):
    """The menu bar script's notification title says why, and an older board without "why" gets the title it always had.
    Tiêu đề thông báo của script thanh menu nói vì sao, và bảng cũ không có "why" nhận đúng tiêu đề như trước."""

    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="test-menubar-")
        with mock.patch.dict(os.environ, {"AI_WORKER_MENUBAR_DIR": self.dir}):
            spec = importlib.util.spec_from_file_location("menubar_script", os.path.join(os.path.dirname(__file__), "menubar", "ai-worker.1m.py"))
            self.m = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(self.m)

    def test_title_per_reason(self):
        self.assertEqual(self.m.wait_title("auth"), "Sign in to Claude again")
        self.assertEqual(self.m.wait_title("permission"), "Waiting for permission")
        for why in ("question", None, "", 3, "lunch"):
            self.assertEqual(self.m.wait_title(why), "Waiting for an answer")

    def test_a_long_wait_is_told_with_its_reason(self):
        told = []
        self.m.notify = lambda title, text, who=None: told.append(title)
        since = int((NOW - 20 * 60) * 1000)
        self.m.remind({"notify": True, "notifyMinutes": 10, "waiting": [{"name": "An", "since": since, "why": "auth"}, {"name": "Binh", "since": since}]})
        self.assertEqual(sorted(told), ["Sign in to Claude again", "Waiting for an answer"])


if __name__ == "__main__":
    unittest.main()
