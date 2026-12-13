import { createContext, useContext, useState } from 'react';
import { login, session } from './api.js';

const AuthContext = createContext(null);

export function AuthProvider({ children }) {
  const [user, setUser] = useState(() => session.get()?.user || null);

  async function signIn(email, password) {
    const u = await login(email, password);
    if (u.role === 'assure') {
      session.clear();
      throw new Error(
        "Ce portail est réservé aux experts et aux administrateurs. " +
          "Les assurés utilisent l'application mobile."
      );
    }
    setUser(u);
    return u;
  }

  function signOut() {
    session.clear();
    setUser(null);
  }

  function refreshUser(updatedUser) {
    const current = session.get();
    const nextUser = updatedUser
      ? { ...(current?.user || {}), ...updatedUser }
      : current?.user || null;

    if (current && nextUser) {
      session.set({ ...current, user: nextUser });
    }
    setUser(nextUser);
  }

  return (
    <AuthContext.Provider value={{ user, signIn, signOut, refreshUser }}>
      {children}
    </AuthContext.Provider>
  );
}

export const useAuth = () => useContext(AuthContext);