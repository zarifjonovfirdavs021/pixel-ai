import json
import os
import sys
import threading
import tkinter as tk
from tkinter import scrolledtext
import urllib.request
import urllib.error

APP_NAME = "Pixel AI"
MODEL_NAME = "gemini-3.5-flash-lite"

def app_dir() -> str:
    if getattr(sys, "frozen", False):
        return os.path.dirname(sys.executable)
    return os.path.dirname(os.path.abspath(__file__))

HISTORY_FILE = os.path.join(app_dir(), "chat_history.json")
API_KEY_FILE = os.path.join(app_dir(), "gemini_api_key.txt")

def load_api_key() -> str:
    env_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if env_key:
        return env_key
    if os.path.exists(API_KEY_FILE):
        try:
            with open(API_KEY_FILE, "r", encoding="utf-8") as f:
                return f.read().strip()
        except OSError:
            pass
    return ""

def ask_gemini(prompt: str, api_key: str) -> str:
    if not api_key:
        return (
            "API kalit topilmadi. Loyiha papkasida gemini_api_key.txt yarating "
            "yoki GEMINI_API_KEY muhit o‘zgaruvchisini sozlang."
        )
    url = (
        f"https://generativelanguage.googleapis.com/v1beta/models/"
        f"{MODEL_NAME}:generateContent?key={api_key}"
    )
    payload = {
        "systemInstruction": {
            "parts": [{"text": "Sen Pixel AI ismli aniq va foydali O‘zbek tilidagi yordamchisan."}]
        },
        "contents": [{"role": "user", "parts": [{"text": prompt}]}],
    }
    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            parts = data.get("candidates", [{}])[0].get("content", {}).get("parts", [])
            text = "".join(p.get("text", "") for p in parts).strip()
            return text or "Javob bo‘sh qaytdi."
    except urllib.error.HTTPError as e:
        return f"API xatosi ({e.code}): kalit yoki kvotani tekshiring."
    except Exception:
        return "Internet ulanishini tekshirib, qaytadan urinib ko‘ring."

class PixelAIApp:
    def __init__(self, root: tk.Tk) -> None:
        self.root = root
        self.root.title(APP_NAME)
        self.root.geometry("820x540")
        self.root.configure(bg="#0d1117")

        top = tk.Frame(root, bg="#161b22", padx=12, pady=10)
        top.pack(fill=tk.X)

        tk.Label(
            top, text=APP_NAME, bg="#161b22", fg="#e6edf3",
            font=("Segoe UI", 13, "bold")
        ).pack(side=tk.LEFT)

        tk.Button(
            top, text="Tarixni tozalash", bg="#21262d", fg="#e6edf3",
            relief=tk.FLAT, padx=10, pady=4, command=self.clear_history
        ).pack(side=tk.RIGHT, padx=(6, 0))

        tk.Button(
            top, text="/help", bg="#21262d", fg="#58a6ff",
            relief=tk.FLAT, padx=10, pady=4, command=self.show_help
        ).pack(side=tk.RIGHT)

        self.chat = scrolledtext.ScrolledText(
            root, bg="#0d1117", fg="#e6edf3", insertbackground="#e6edf3",
            font=("Segoe UI", 10), wrap=tk.WORD, padx=14, pady=12, state=tk.DISABLED
        )
        self.chat.pack(fill=tk.BOTH, expand=True, padx=12, pady=10)

        bottom = tk.Frame(root, bg="#161b22", padx=10, pady=10)
        bottom.pack(fill=tk.X)

        self.entry = tk.Entry(
            bottom, bg="#0d1117", fg="#e6edf3", insertbackground="#e6edf3",
            font=("Segoe UI", 10), relief=tk.FLAT
        )
        self.entry.pack(side=tk.LEFT, fill=tk.X, expand=True, ipady=7, padx=(0, 8))
        self.entry.bind("<Return>", lambda _e: self.send_message())

        tk.Button(
            bottom, text="Yuborish", bg="#238636", fg="#ffffff",
            font=("Segoe UI", 10, "bold"), relief=tk.FLAT, padx=16, pady=6,
            command=self.send_message
        ).pack(side=tk.RIGHT)

        self.messages = self._load_history()
        if not self.messages:
            self._append_local("AI", "Assalomu alaykum! Savol bering yoki /help buyrug‘ini yozing.")
        else:
            for m in self.messages:
                self._render_line(m["sender"], m["text"])

    def _load_history(self):
        if os.path.exists(HISTORY_FILE):
            try:
                with open(HISTORY_FILE, "r", encoding="utf-8") as f:
                    data = json.load(f)
                    if isinstance(data, list):
                        return data
            except Exception:
                pass
        return []

    def _save_history(self):
        try:
            with open(HISTORY_FILE, "w", encoding="utf-8") as f:
                json.dump(self.messages[-100:], f, ensure_ascii=False, indent=2)
        except OSError:
            pass

    def _render_line(self, sender: str, text: str):
        self.chat.configure(state=tk.NORMAL)
        self.chat.insert(tk.END, f"{sender}: {text}\n\n")
        self.chat.see(tk.END)
        self.chat.configure(state=tk.DISABLED)

    def _append_local(self, sender: str, text: str):
        self.messages.append({"sender": sender, "text": text})
        self._save_history()
        self._render_line(sender, text)

    def show_help(self):
        self._append_local("Pixel AI", "Buyruqlar: /help — yordam; Enter — yuborish; Tarixni tozalash — chatni o‘chirish.")

    def clear_history(self):
        self.messages = []
        if os.path.exists(HISTORY_FILE):
            try:
                os.remove(HISTORY_FILE)
            except OSError:
                pass
        self.chat.configure(state=tk.NORMAL)
        self.chat.delete("1.0", tk.END)
        self.chat.configure(state=tk.DISABLED)
        self._append_local("Pixel AI", "Tarix tozalandi.")

    def send_message(self):
        text = self.entry.get().strip()
        if not text:
            return
        self.entry.delete(0, tk.END)
        self._append_local("Siz", text)

        if text.lower() == "/help":
            self.show_help()
            return

        api_key = load_api_key()
        threading.Thread(target=self._worker, args=(text, api_key), daemon=True).start()

    def _worker(self, prompt: str, api_key: str):
        reply = ask_gemini(prompt, api_key)
        self.root.after(0, lambda: self._append_local("Pixel AI", reply))

if __name__ == "__main__":
    root = tk.Tk()
    PixelAIApp(root)
    root.mainloop()
