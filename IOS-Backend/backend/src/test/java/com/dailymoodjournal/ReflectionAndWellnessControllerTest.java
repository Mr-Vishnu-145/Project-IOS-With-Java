package com.dailymoodjournal;

import com.dailymoodjournal.repository.JournalEntryRepository;
import com.dailymoodjournal.repository.ReflectionResponseRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.is;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
class ReflectionAndWellnessControllerTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JournalEntryRepository journalRepository;

    @Autowired
    private ReflectionResponseRepository reflectionRepository;

    @Autowired
    private ObjectMapper objectMapper;

    @BeforeEach
    void cleanDatabase() {
        reflectionRepository.deleteAll();
        journalRepository.deleteAll();
    }

    @Test
    void reflectionCrudAttachAndPromoteFlow() throws Exception {
        // Create standalone reflection response
        String createReflection = """
                {
                  "promptCategory": "Gratitude",
                  "promptQuestion": "What small moment brought warmth today?",
                  "responseText": "Warm tea and morning sunlight through the window.",
                  "mood": "Grateful",
                  "reflectionDate": "2026-12-05"
                }
                """;

        MvcResult created = mockMvc.perform(post("/api/reflections")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(createReflection))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.promptCategory", is("Gratitude")))
                .andExpect(jsonPath("$.wordCount", is(8)))
                .andReturn();

        String reflectionId = objectMapper.readTree(created.getResponse().getContentAsString()).get("id").asText();

        // Update reflection
        String updateReflection = """
                {
                  "promptCategory": "Self-Growth",
                  "promptQuestion": "What helped you stay grounded?",
                  "responseText": "Taking five slow breaths before starting work.",
                  "mood": "Calm",
                  "reflectionDate": "2026-12-05"
                }
                """;

        mockMvc.perform(put("/api/reflections/{id}", reflectionId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(updateReflection))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.promptCategory", is("Self-Growth")))
                .andExpect(jsonPath("$.wordCount", is(7)));

        // Filter by category
        mockMvc.perform(get("/api/reflections").param("category", "Self-Growth"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(1)));

        // Promote to a new journal entry
        mockMvc.perform(post("/api/reflections/{id}/promote", reflectionId))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.promptCategory", is("Self-Growth")))
                .andExpect(jsonPath("$.mood", is("Calm")));

        // Create another reflection and attach to an existing entry
        MvcResult entryResult = mockMvc.perform(post("/api/entries")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "title": "Evening Check-In",
                                  "notes": "Steady afternoon.",
                                  "mood": "Happy",
                                  "category": "Personal",
                                  "journalDate": "2026-12-05",
                                  "status": "Published",
                                  "isPinned": false
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();
        String entryId = objectMapper.readTree(entryResult.getResponse().getContentAsString()).get("id").asText();

        MvcResult r2 = mockMvc.perform(post("/api/reflections")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(createReflection))
                .andExpect(status().isCreated())
                .andReturn();
        String r2Id = objectMapper.readTree(r2.getResponse().getContentAsString()).get("id").asText();

        mockMvc.perform(post("/api/reflections/{id}/attach/{entryId}", r2Id, entryId))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.promptCategory", is("Gratitude")));

        // Delete reflection
        mockMvc.perform(delete("/api/reflections/{id}", r2Id))
                .andExpect(status().isNoContent());
    }

    @Test
    void reflectionRejectsBlankResponseAndInvalidCategory() throws Exception {
        mockMvc.perform(post("/api/reflections")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "promptCategory": "Gratitude",
                                  "promptQuestion": "What went well?",
                                  "responseText": "   ",
                                  "reflectionDate": "2026-12-05"
                                }
                                """))
                .andExpect(status().isBadRequest());

        mockMvc.perform(get("/api/reflections").param("category", "NotARealCategory"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void streaksDeduplicateSameDayAndRespectMonthBoundaries() throws Exception {
        // Two entries on Dec 5, one on Dec 4, one on Nov 30 (gap on Dec 1-3), one on Dec 31 2025
        createEntry("Dec 5 AM", "2026-12-05", false);
        createEntry("Dec 5 PM", "2026-12-05", false);
        createEntry("Dec 4", "2026-12-04", false);
        createEntry("Nov 30", "2026-11-30", false);
        createEntry("Nov 29", "2026-11-29", false);
        createEntry("Nov 28", "2026-11-28", false);

        mockMvc.perform(get("/api/entries/streaks")
                        .param("referenceDate", "2026-12-05")
                        .param("weeklyGoal", "4"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.currentStreak", is(2)))
                .andExpect(jsonPath("$.longestStreak", is(3)))
                .andExpect(jsonPath("$.weeklyGoal", is(4)))
                .andExpect(jsonPath("$.entriesThisWeek", is(4)))
                .andExpect(jsonPath("$.todayLogged", is(true)))
                .andExpect(jsonPath("$.totalActiveDays", is(5)));
    }

    @Test
    void streaksHandleYearBoundaryCorrectly() throws Exception {
        createEntry("NYE", "2025-12-31", false);
        createEntry("Jan 1", "2026-01-01", false);
        createEntry("Jan 2", "2026-01-02", false);

        mockMvc.perform(get("/api/entries/streaks")
                        .param("referenceDate", "2026-01-02")
                        .param("weeklyGoal", "5"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.currentStreak", is(3)))
                .andExpect(jsonPath("$.longestStreak", is(3)));
    }

    @Test
    void memoriesSupportOnThisDayLeapYearAndFavorites() throws Exception {
        // Past year matching Dec 5 + leap year Feb 29 + recent entry
        String pastYearId = createEntry("One Year Ago", "2025-12-05", true);
        createEntry("Two Months Ago", "2026-10-10", false);
        createEntry("Leap Day Memory", "2024-02-29", false);
        createEntry("Today Entry", "2026-12-05", false);

        mockMvc.perform(get("/api/entries/memories").param("referenceDate", "2026-12-05"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.onThisDay", hasSize(1)))
                .andExpect(jsonPath("$.onThisDay[0].title", is("One Year Ago")))
                .andExpect(jsonPath("$.previousMonths", hasSize(3)))
                .andExpect(jsonPath("$.favorites", hasSize(1)))
                .andExpect(jsonPath("$.timeline", hasSize(3)));

        // Non-leap year Feb 28 should surface Feb 29 leap-day entry
        mockMvc.perform(get("/api/entries/memories").param("referenceDate", "2026-02-28"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.onThisDay", hasSize(1)))
                .andExpect(jsonPath("$.onThisDay[0].title", is("Leap Day Memory")));

        // Unfavorite via PATCH /api/entries/{id}/favorite
        mockMvc.perform(patch("/api/entries/{id}/favorite", pastYearId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"favorite\":false}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.isFavorite", is(false)));
    }

    private String createEntry(String title, String date, boolean favorite) throws Exception {
        String payload = """
                {
                  "title": "%s",
                  "notes": "Reflection notes for %s.",
                  "mood": "Calm",
                  "category": "Personal",
                  "journalDate": "%s",
                  "status": "Published",
                  "isPinned": false,
                  "isFavorite": %s,
                  "tags": ["Mindfulness", "Daily"]
                }
                """.formatted(title, title, date, favorite);
        MvcResult result = mockMvc.perform(post("/api/entries")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(payload))
                .andExpect(status().isCreated())
                .andReturn();
        JsonNode node = objectMapper.readTree(result.getResponse().getContentAsString());
        return node.get("id").asText();
    }
}
