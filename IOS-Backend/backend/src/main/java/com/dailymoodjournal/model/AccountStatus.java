package com.dailymoodjournal.model;

public enum AccountStatus {
    ACTIVE,
    SUSPENDED,
    DISABLED;

    public boolean isActive() {
        return this == ACTIVE;
    }
}
