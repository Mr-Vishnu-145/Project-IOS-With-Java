package com.dailymoodjournal.model;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;

public enum CalmActivityType {
    BREATHING("Breathing"),
    GROUNDING("Grounding"),
    MINDFULNESS("Mindfulness"),
    GRATITUDE("Gratitude"),
    EDUCATION("Education");

    private final String displayName;

    CalmActivityType(String displayName) {
        this.displayName = displayName;
    }

    @JsonValue
    public String getDisplayName() {
        return displayName;
    }

    @JsonCreator
    public static CalmActivityType fromValue(String value) {
        if (value == null || value.isBlank()) {
            throw new IllegalArgumentException("Activity type cannot be null or blank.");
        }
        String normalized = value.trim();
        for (CalmActivityType type : values()) {
            if (type.displayName.equalsIgnoreCase(normalized) || type.name().equalsIgnoreCase(normalized)) {
                return type;
            }
        }
        throw new IllegalArgumentException("Unsupported calm activity type: " + value);
    }
}

