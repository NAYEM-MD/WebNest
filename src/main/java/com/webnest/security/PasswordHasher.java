package com.webnest.security;

import org.mindrot.jbcrypt.BCrypt;

/**
 * BCrypt password hashing helper.
 *
 * <p>Passwords must never be stored in plain text. Use {@link #hash(String)}
 * when a user registers or changes their password, and
 * {@link #verify(String, String)} when they log in.</p>
 */
public final class PasswordHasher {

    /** BCrypt cost factor (log2 of the iteration count). */
    static final int COST = 12;

    private PasswordHasher() {
        // Utility class: no instances.
    }

    /**
     * Hashes a plain-text password with a fresh random salt.
     *
     * @param password the plain-text password; must not be null or blank
     * @return the BCrypt hash to store in {@code users.password_hash}
     * @throws IllegalArgumentException if the password is null or blank
     */
    public static String hash(String password) {
        if (password == null || password.isBlank()) {
            throw new IllegalArgumentException("Password must not be null or blank");
        }
        return BCrypt.hashpw(password, BCrypt.gensalt(COST));
    }

    /**
     * Checks a plain-text password against a stored BCrypt hash.
     *
     * @param password the plain-text password supplied at login
     * @param storedHash the hash stored for the user
     * @return {@code true} only if the password matches; {@code false} for
     *         null/blank input or a malformed stored hash
     */
    public static boolean verify(String password, String storedHash) {
        if (password == null || password.isBlank()
                || storedHash == null || storedHash.isBlank()) {
            return false;
        }
        try {
            return BCrypt.checkpw(password, storedHash);
        } catch (RuntimeException e) {
            // Malformed hash (for example a placeholder seed value):
            // fail safely instead of leaking an exception to the login flow.
            return false;
        }
    }
}
