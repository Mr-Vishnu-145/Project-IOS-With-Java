package com.dailymoodjournal.model;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;

public enum EntryStatus {
    DRAFT("Draft"),
    PUBLISHED("Published");

    private final String displayName;

    EntryStatus(String displayName) {
        this.displayName = displayName;
    }

    @JsonValue
    public String getDisplayName() {
        return displayName;
    }

    @JsonCreator
    public static EntryStatus fromValue(String value) {
        if (value == null) {
            throw new IllegalArgumentException("Status cannot be null.");
        }
        String normalized = value.trim();
        for (EntryStatus status : values()) {
            if (status.displayName.equalsIgnoreCase(normalized) || status.name().equalsIgnoreCase(normalized)) {
                return status;
            }
        }
        throw new IllegalArgumentException("Unsupported status value: " + value);
    }
}
