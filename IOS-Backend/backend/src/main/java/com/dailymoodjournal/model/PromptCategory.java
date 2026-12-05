package com.dailymoodjournal.model;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;

public enum PromptCategory {
    GRATITUDE("Gratitude"),
    SELF_GROWTH("Self-Growth"),
    RELATIONSHIPS("Relationships"),
    DAILY_WINS("Daily Wins"),
    EMOTIONAL_AWARENESS("Emotional Awareness"),
    PERSONAL_REFLECTION("Personal Reflection");

    private final String displayName;

    PromptCategory(String displayName) {
        this.displayName = displayName;
    }

    @JsonValue
    public String getDisplayName() {
        return displayName;
    }

    @JsonCreator
    public static PromptCategory fromValue(String value) {
        if (value == null) {
            throw new IllegalArgumentException("Prompt category cannot be null.");
        }
        String normalized = value.trim();
        for (PromptCategory category : values()) {
            if (category.displayName.equalsIgnoreCase(normalized) || category.name().equalsIgnoreCase(normalized)) {
                return category;
            }
        }
        throw new IllegalArgumentException("Unsupported prompt category value: " + value);
    }
}
