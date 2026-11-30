#!/usr/bin/env python3
"""Tkinter GUI front end for build-kali-portable.sh; builder retains safety checks."""
import os, shlex, shutil, subprocess, tkinter as tk
from tkinter import ttk, filedialog, messagebox
from urllib.parse import urlparse

ROOT = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.join(ROOT, "build-kali-portable.sh")

def disks():
    out = subprocess.run(["lsblk","-dnpo","NAME,SIZE,MODEL,TRAN,TYPE"],
                         text=True, capture_output=True, check=True).stdout
    rows = []
    for line in out.splitlines():
        parts = line.split(None, 4)
        if len(parts) >= 5 and parts[4] == "disk":
            dev,size,model,tran = parts[:4]
            label = f"{dev} — {size} — {model.strip() or 'Unknown model'} ({tran.strip() or '?'})"
            rows.append((dev,label))
    return rows

class App:
    def __init__(self, root):
        self.root=root; root.title("Kali Portable Drive Builder"); root.geometry("720x430")
        self.source=tk.StringVar(value="url"); self.url=tk.StringVar()
        self.path=tk.StringVar(); self.sha=tk.StringVar(); self.target=tk.StringVar()
        box=ttk.Frame(root,padding=16); box.pack(fill="both",expand=True)
        ttk.Label(box,text="Kali Linux Portable Drive Builder",font=("TkDefaultFont",15,"bold")).pack(anchor="w")
        ttk.Label(box,text="Choose an ISO source and a whole target disk. The builder will retain its own validation and destructive confirmations.",wraplength=680).pack(anchor="w",pady=8)
        src=ttk.LabelFrame(box,text="ISO source",padding=10); src.pack(fill="x",pady=6)
        ttk.Radiobutton(src,text="Download from URL",variable=self.source,value="url",command=self.toggle).grid(row=0,column=0,sticky="w")
        ttk.Radiobutton(src,text="Local ISO",variable=self.source,value="local",command=self.toggle).grid(row=0,column=1,sticky="w")
        self.urlentry=ttk.Entry(src,textvariable=self.url); self.urlentry.grid(row=1,column=0,columnspan=2,sticky="ew",pady=6)
        self.pathentry=ttk.Entry(src,textvariable=self.path); self.pathentry.grid(row=2,column=0,sticky="ew")
        self.browse=ttk.Button(src,text="Browse…",command=self.choose); self.browse.grid(row=2,column=1,padx=8)
        ttk.Label(src,text="Expected SHA-256 (optional; builder prompts if blank):").grid(row=3,column=0,columnspan=2,sticky="w",pady=(10,3))
        ttk.Entry(src,textvariable=self.sha).grid(row=4,column=0,columnspan=2,sticky="ew")
        src.columnconfigure(0,weight=1)
        dev=ttk.LabelFrame(box,text="Target whole disk — existing data will be erased",padding=10); dev.pack(fill="x",pady=6)
        self.combo=ttk.Combobox(dev,textvariable=self.target,state="readonly"); self.combo.pack(side="left",fill="x",expand=True)
        ttk.Button(dev,text="Refresh",command=self.refresh).pack(side="left",padx=8)
        ttk.Button(box,text="Review and open builder terminal",command=self.launch).pack(anchor="e",pady=10)
        self.toggle(); self.refresh()
    def toggle(self):
        remote=self.source.get()=="url"
        self.urlentry.configure(state="normal" if remote else "disabled")
        self.pathentry.configure(state="disabled" if remote else "normal")
        self.browse.configure(state="disabled" if remote else "normal")
    def choose(self):
        f=filedialog.askopenfilename(filetypes=[("ISO images","*.iso"),("All files","*")])
        if f: self.path.set(f)
    def refresh(self):
        try: rows=disks()
        except Exception as e:
            messagebox.showerror("Disk listing failed",str(e)); return
        self.mapping={label:dev for dev,label in rows}; self.combo["values"]=list(self.mapping)
        if self.target.get() not in self.mapping: self.target.set(next(iter(self.mapping),""))
    def launch(self):
        if not os.path.isfile(BUILDER):
            messagebox.showerror("Builder not found", f"Expected beside GUI:\n{builder}")
        if self.target.get() not in getattr(self,"mapping",{}):
            messagebox.showwarning("Select disk","Choose a detected whole disk."); return
        args=[]
        if self.source.get()=="url":
            url=self.url.get().strip(); u=urlparse(url)
            if u.scheme not in ("http","https") or not u.netloc:
                messagebox.showwarning("Invalid URL","Enter a complete HTTP(S) ISO URL."); return
            args += ["--iso-url",url]
        else:
            f=self.path.get().strip()
            if not os.path.isfile(f) or not f.lower().endswith(".iso"):
                messagebox.showwarning("Select ISO","Choose an existing .iso file."); return
            args += ["--iso-path",os.path.abspath(f)]
        sha=self.sha.get().strip()
        if sha:
            if len(sha)!=64 or any(c not in "0123456789abcdefABCDEF" for c in sha):
                messagebox.showwarning("Invalid SHA-256","Checksum must be 64 hexadecimal characters."); return
            args += ["--checksum",sha]
        dev=self.mapping[self.target.get()]
        if not messagebox.askyesno("Confirm target",f"Target: {dev}\n\nThe default build erases this disk. Verify the device carefully. Continue to the builder's terminal prompts?",icon="warning"): return
        cmd=["sudo","bash",BUILDER,*args,dev]
        term=shutil.which("x-terminal-emulator")
        if not term:
            messagebox.showerror("Terminal not found","Could not find x-terminal-emulator. Run the builder from a terminal:\n\n"+shlex.join(cmd)); return
        script=f"{shlex.join(cmd)}; rc=$?; echo; echo Builder exited with code $rc; read -r -p 'Press Enter to close…' _"
        try: subprocess.Popen([term,"-e","bash","-lc",script],cwd=ROOT)
        except OSError as e: messagebox.showerror("Launch failed",str(e))
def main():
    root=tk.Tk(); App(root); root.mainloop()
if __name__=="__main__": main()
