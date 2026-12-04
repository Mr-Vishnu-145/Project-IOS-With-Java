package com.dailymoodjournal.model;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;

public enum Mood {
    VERY_HAPPY("Very Happy", "😄"),
    HAPPY("Happy", "🙂"),
    NEUTRAL("Neutral", "😐"),
    SAD("Sad", "😔"),
    VERY_SAD("Very Sad", "😢"),
    ANXIOUS("Anxious", "😰"),
    ANGRY("Angry", "😠"),
    CALM("Calm", "😌"),
    GRATEFUL("Grateful", "🙏"),
    TIRED("Tired", "😴");

    private final String displayName;
    private final String emoji;

    Mood(String displayName, String emoji) {
        this.displayName = displayName;
        this.emoji = emoji;
    }

    @JsonValue
    public String getDisplayName() {
        return displayName;
    }

    public String getEmoji() {
        return emoji;
    }

    @JsonCreator
    public static Mood fromValue(String value) {
        if (value == null) {
            throw new IllegalArgumentException("Mood cannot be null.");
        }
        String normalized = value.trim();
        for (Mood mood : values()) {
            if (mood.displayName.equalsIgnoreCase(normalized) || mood.name().equalsIgnoreCase(normalized)) {
                return mood;
            }
        }
        throw new IllegalArgumentException("Unsupported mood value: " + value);
    }
}
