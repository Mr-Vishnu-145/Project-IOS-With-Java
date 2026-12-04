package com.dailymoodjournal.model;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;

public enum JournalCategory {
    PERSONAL("Personal"),
    FAMILY("Family"),
    FRIENDS("Friends"),
    STUDIES("Studies"),
    WORK("Work"),
    HEALTH_AND_WELLNESS("Health and Wellness"),
    ACHIEVEMENTS("Achievements"),
    OTHER("Other");

    private final String displayName;

    JournalCategory(String displayName) {
        this.displayName = displayName;
    }

    @JsonValue
    public String getDisplayName() {
        return displayName;
    }

    @JsonCreator
    public static JournalCategory fromValue(String value) {
        if (value == null) {
            throw new IllegalArgumentException("Category cannot be null.");
        }
        String normalized = value.trim();
        for (JournalCategory category : values()) {
            if (category.displayName.equalsIgnoreCase(normalized) || category.name().equalsIgnoreCase(normalized)) {
                return category;
            }
        }
        throw new IllegalArgumentException("Unsupported category value: " + value);
    }
}
