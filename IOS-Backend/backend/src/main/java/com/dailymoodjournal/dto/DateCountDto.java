package com.dailymoodjournal.dto;

import java.time.LocalDate;

public record DateCountDto(
        LocalDate date,
        long count
) {
}

