package com.dailymoodjournal.dto;

import com.dailymoodjournal.model.Mood;

public record MoodCountDto(
        Mood mood,
        String emoji,
        long count
) {
}
