package com.dailymoodjournal.dto;

import java.util.List;

public record MemoriesResponse(
        List<JournalEntryResponse> onThisDay,
        List<JournalEntryResponse> previousMonths,
        List<JournalEntryResponse> favorites,
        List<JournalEntryResponse> timeline
) {
}
