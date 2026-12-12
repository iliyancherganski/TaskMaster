"use client";

import React, { useState } from "react";
import type { User as SupabaseAuthUser } from "@supabase/supabase-js";
import { ShieldCheck, LogIn, LogOut, UserPlus, Loader2, Mail, Lock } from "lucide-react";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { supabase } from "@/lib/supabase/client";

interface AuthFormProps {
  onSuccess?: () => void;
}

export function SupabaseAuthForm({ onSuccess }: AuthFormProps) {
  const [mode, setMode] = useState<"signin" | "signup">("signin");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [fullName, setFullName] = useState("");
  const [isLoading, setIsLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    setNotice(null);

    const trimmedEmail = email.trim();
    if (!trimmedEmail || !password) {
      setError("Please enter both email and password.");
      return;
    }

    setIsLoading(true);
    try {
      if (mode === "signin") {
        const { error: signInErr } = await supabase.auth.signInWithPassword({
          email: trimmedEmail,
          password,
        });
        if (signInErr) throw signInErr;
        onSuccess?.();
      } else {
        const { data, error: signUpErr } = await supabase.auth.signUp({
          email: trimmedEmail,
          password,
          options: {
            data: {
              full_name: fullName.trim() || trimmedEmail.split("@")[0],
            },
          },
        });
        if (signUpErr) throw signUpErr;
        if (data.session) {
          onSuccess?.();
        } else {
          setNotice("Account created! Check your email inbox if confirmation is enabled in Supabase, then sign in.");
          setMode("signin");
        }
      }
    } catch (err: any) {
      setError(err?.message || "Authentication failed. Please verify your credentials.");
    } finally {
      setIsLoading(false);
    }
  };

  return (
    <form onSubmit={handleSubmit} className="space-y-3.5 text-xs">
      <div className="flex items-center p-1 rounded-lg bg-muted/60 border border-border/60">
        <button
          type="button"
          onClick={() => {
            setMode("signin");
            setError(null);
            setNotice(null);
          }}
          className={`flex-1 flex items-center justify-center gap-1.5 py-1.5 rounded-md font-semibold transition-all cursor-pointer ${
            mode === "signin"
              ? "bg-background text-foreground shadow-2xs"
              : "text-muted-foreground hover:text-foreground"
          }`}
        >
          <LogIn className="h-3.5 w-3.5" />
          <span>Sign In</span>
        </button>
        <button
          type="button"
          onClick={() => {
            setMode("signup");
            setError(null);
            setNotice(null);
          }}
          className={`flex-1 flex items-center justify-center gap-1.5 py-1.5 rounded-md font-semibold transition-all cursor-pointer ${
            mode === "signup"
              ? "bg-background text-foreground shadow-2xs"
              : "text-muted-foreground hover:text-foreground"
          }`}
        >
          <UserPlus className="h-3.5 w-3.5" />
          <span>Create Account</span>
        </button>
      </div>

      {mode === "signup" && (
        <div className="space-y-1">
          <Label className="text-xs">Display Name</Label>
          <Input
            type="text"
            value={fullName}
            onChange={(e) => setFullName(e.target.value)}
            placeholder="Alex Rivera"
            className="h-9 text-xs"
            autoComplete="name"
          />
        </div>
      )}

      <div className="space-y-1">
        <Label className="text-xs flex items-center gap-1">
          <Mail className="h-3 w-3 text-muted-foreground" /> Email
        </Label>
        <Input
          type="email"
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          placeholder="you@team.dev"
          className="h-9 text-xs"
          autoComplete="email"
          required
        />
      </div>

      <div className="space-y-1">
        <Label className="text-xs flex items-center gap-1">
          <Lock className="h-3 w-3 text-muted-foreground" /> Password
        </Label>
        <Input
          type="password"
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          placeholder="••••••••"
          className="h-9 text-xs"
          autoComplete={mode === "signin" ? "current-password" : "new-password"}
          minLength={6}
          required
        />
      </div>

      {error && (
        <p className="text-xs text-destructive font-medium bg-destructive/10 border border-destructive/20 rounded-lg p-2">
          {error}
        </p>
      )}

      {notice && (
        <p className="text-xs text-emerald-700 dark:text-emerald-400 font-medium bg-emerald-500/10 border border-emerald-500/25 rounded-lg p-2">
          {notice}
        </p>
      )}

      <Button type="submit" className="w-full h-9 text-xs gap-1.5" disabled={isLoading}>
        {isLoading ? (
          <Loader2 className="h-3.5 w-3.5 animate-spin" />
        ) : mode === "signin" ? (
          <LogIn className="h-3.5 w-3.5" />
        ) : (
          <UserPlus className="h-3.5 w-3.5" />
        )}
        <span>{mode === "signin" ? "Sign In to Workspace" : "Create Team Account"}</span>
      </Button>
    </form>
  );
}

interface AuthModalProps {
  isOpen: boolean;
  onClose: () => void;
  authUser: SupabaseAuthUser | null;
  onAuthChanged?: () => void;
}

export function AuthModal({ isOpen, onClose, authUser, onAuthChanged }: AuthModalProps) {
  const [isSigningOut, setIsSigningOut] = useState(false);

  const handleSignOut = async () => {
    setIsSigningOut(true);
    try {
      await supabase.auth.signOut();
      onAuthChanged?.();
      onClose();
    } finally {
      setIsSigningOut(false);
    }
  };

  return (
    <Dialog open={isOpen} onOpenChange={(open) => !open && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2 text-base">
            <ShieldCheck className="h-5 w-5 text-primary" />
            <span>Supabase Workspace Authentication</span>
          </DialogTitle>
          <DialogDescription className="text-xs">
            Authenticate with Supabase Auth to access RLS-protected tables and storage buckets.
          </DialogDescription>
        </DialogHeader>

        {authUser ? (
          <div className="space-y-4 text-xs">
            <div className="p-3.5 rounded-xl border bg-emerald-500/10 border-emerald-500/25 space-y-1">
              <div className="font-semibold text-emerald-700 dark:text-emerald-300 flex items-center gap-1.5">
                <ShieldCheck className="h-4 w-4" />
                <span>Authenticated Session Active</span>
              </div>
              <p className="text-muted-foreground font-mono text-[11px] truncate">
                {authUser.email}
              </p>
            </div>

            <Button
              type="button"
              variant="outline"
              onClick={handleSignOut}
              disabled={isSigningOut}
              className="w-full h-9 text-xs gap-1.5 text-destructive hover:text-destructive"
            >
              {isSigningOut ? (
                <Loader2 className="h-3.5 w-3.5 animate-spin" />
              ) : (
                <LogOut className="h-3.5 w-3.5" />
              )}
              <span>Sign Out</span>
            </Button>
          </div>
        ) : (
          <SupabaseAuthForm
            onSuccess={() => {
              onAuthChanged?.();
              onClose();
            }}
          />
        )}
      </DialogContent>
    </Dialog>
  );
}
