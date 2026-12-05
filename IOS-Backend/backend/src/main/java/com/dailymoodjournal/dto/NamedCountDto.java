package com.dailymoodjournal.dto;

public record NamedCountDto(
        String name,
        long count,
        double percentage
) {
}

