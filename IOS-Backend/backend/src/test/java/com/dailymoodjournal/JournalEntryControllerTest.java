package com.dailymoodjournal;

import com.dailymoodjournal.repository.JournalEntryRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.LocalDate;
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
class JournalEntryControllerTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JournalEntryRepository repository;

    @Autowired
    private ObjectMapper objectMapper;

    @BeforeEach
    void cleanDatabase() {
        repository.deleteAll();
    }

    @Test
    void crudPinStatusAndDashboardFlow() throws Exception {
        String today = LocalDate.now().toString();
        String createPayload = """
                {
                  "title": "Morning Reflection",
                  "notes": "Quiet coffee and planning.",
                  "mood": "Calm",
                  "category": "Personal",
                  "journalDate": "%s",
                  "status": "Published",
                  "isPinned": false
                }
                """.formatted(today);

        MvcResult createResult = mockMvc.perform(post("/api/entries")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(createPayload))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.title", is("Morning Reflection")))
                .andExpect(jsonPath("$.mood", is("Calm")))
                .andReturn();

        JsonNode createdNode = objectMapper.readTree(createResult.getResponse().getContentAsString());
        String id = createdNode.get("id").asText();

        // Pin entry
        mockMvc.perform(patch("/api/entries/{id}/pin", id)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"pinned\":true}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.isPinned", is(true)));

        // Move to Draft
        mockMvc.perform(patch("/api/entries/{id}/status", id)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"status\":\"Draft\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status", is("Draft")));

        // Update entry
        String updatePayload = """
                {
                  "title": "Updated Morning Reflection",
                  "notes": "Updated notes after walk.",
                  "mood": "Grateful",
                  "category": "Health and Wellness",
                  "journalDate": "%s",
                  "status": "Published",
                  "isPinned": true
                }
                """.formatted(today);

        mockMvc.perform(put("/api/entries/{id}", id)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(updatePayload))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.title", is("Updated Morning Reflection")))
                .andExpect(jsonPath("$.mood", is("Grateful")));

        // Dashboard stats reflect the entry
        mockMvc.perform(get("/api/entries/dashboard").param("referenceDate", today))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalEntries", is(1)))
                .andExpect(jsonPath("$.entriesThisWeek", is(1)))
                .andExpect(jsonPath("$.publishedCount", is(1)))
                .andExpect(jsonPath("$.pinnedCount", is(1)));

        // Delete entry
        mockMvc.perform(delete("/api/entries/{id}", id))
                .andExpect(status().isNoContent());

        mockMvc.perform(get("/api/entries/{id}", id))
                .andExpect(status().isNotFound());
    }

    @Test
    void validationRejectsEmptyTitleAndEmptyNotesForPublished() throws Exception {
        String emptyTitle = """
                {
                  "title": "   ",
                  "notes": "Some notes",
                  "mood": "Happy",
                  "category": "Work",
                  "journalDate": "2026-12-01",
                  "status": "Published",
                  "isPinned": false
                }
                """;

        mockMvc.perform(post("/api/entries")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(emptyTitle))
                .andExpect(status().isBadRequest());

        String emptyPublishedNotes = """
                {
                  "title": "Valid Title",
                  "notes": "   ",
                  "mood": "Happy",
                  "category": "Work",
                  "journalDate": "2026-12-01",
                  "status": "Published",
                  "isPinned": false
                }
                """;

        mockMvc.perform(post("/api/entries")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(emptyPublishedNotes))
                .andExpect(status().isBadRequest());

        // Draft without notes is allowed
        String draftPayload = """
                {
                  "title": "Quick Draft",
                  "notes": "",
                  "mood": "Neutral",
                  "category": "Other",
                  "journalDate": "2026-12-01",
                  "status": "Draft",
                  "isPinned": false
                }
                """;

        mockMvc.perform(post("/api/entries")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(draftPayload))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.status", is("Draft")));
    }

    @Test
    void searchCombinedFiltersAndSorting() throws Exception {
        mockMvc.perform(post("/api/entries")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "title": "Ocean Walk",
                                  "notes": "Felt peaceful by the water.",
                                  "mood": "Calm",
                                  "category": "Health and Wellness",
                                  "journalDate": "2026-12-01",
                                  "status": "Published",
                                  "isPinned": true
                                }
                                """))
                .andExpect(status().isCreated());

        mockMvc.perform(post("/api/entries")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "title": "Sprint Planning",
                                  "notes": "Lots of tickets.",
                                  "mood": "Tired",
                                  "category": "Work",
                                  "journalDate": "2026-11-28",
                                  "status": "Draft",
                                  "isPinned": false
                                }
                                """))
                .andExpect(status().isCreated());

        mockMvc.perform(get("/api/entries")
                        .param("query", "peaceful")
                        .param("mood", "Calm")
                        .param("category", "Health and Wellness")
                        .param("status", "Published")
                        .param("pinnedOnly", "true"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(1)))
                .andExpect(jsonPath("$[0].title", is("Ocean Walk")));

        // Invalid date range returns 400
        mockMvc.perform(get("/api/entries")
                        .param("startDate", "2026-12-05")
                        .param("endDate", "2026-12-01"))
                .andExpect(status().isBadRequest());
    }
}
