package com.dailymoodjournal.ai;

import com.dailymoodjournal.ai.dto.DifyChatResponse;
import com.dailymoodjournal.ai.model.AiMessageStatus;
import com.dailymoodjournal.ai.repository.AiConversationRepository;
import com.dailymoodjournal.ai.repository.AiFeedbackRepository;
import com.dailymoodjournal.ai.repository.AiJournalAnalysisRepository;
import com.dailymoodjournal.ai.repository.AiMemoryRepository;
import com.dailymoodjournal.ai.repository.AiMessageRepository;
import com.dailymoodjournal.ai.repository.AiRateLimitRepository;
import com.dailymoodjournal.ai.repository.AiUsageRecordRepository;
import com.dailymoodjournal.ai.service.DifyClient;
import com.dailymoodjournal.exception.ServiceUnavailableException;
import com.dailymoodjournal.model.JournalEntry;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.repository.JournalEntryRepository;
import com.dailymoodjournal.repository.RefreshTokenRepository;
import com.dailymoodjournal.repository.RevokedTokenRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.is;
import static org.hamcrest.Matchers.not;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyMap;
import static org.mockito.ArgumentMatchers.argThat;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.reset;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest(properties = {
        "app.security.allow-legacy-public-entries=false",
        "app.ai.enabled=true",
        "app.ai.dify.api-key=test-only-dummy-dify-key",
        "app.ai.max-message-length=200",
        "app.ai.rate-limit.max-requests=5",
        "app.ai.rate-limit.window-seconds=60"
})
@AutoConfigureMockMvc
class AiIntegrationControllerTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @MockitoBean
    private DifyClient difyClient;

    @Autowired
    private AiFeedbackRepository aiFeedbackRepository;

    @Autowired
    private AiUsageRecordRepository aiUsageRecordRepository;

    @Autowired
    private AiMessageRepository aiMessageRepository;

    @Autowired
    private AiJournalAnalysisRepository aiJournalAnalysisRepository;

    @Autowired
    private AiMemoryRepository aiMemoryRepository;

    @Autowired
    private AiConversationRepository aiConversationRepository;

    @Autowired
    private AiRateLimitRepository aiRateLimitRepository;

    @Autowired
    private JournalEntryRepository journalEntryRepository;

    @Autowired
    private RefreshTokenRepository refreshTokenRepository;

    @Autowired
    private RevokedTokenRepository revokedTokenRepository;

    @Autowired
    private AppUserRepository appUserRepository;

    private String userAToken;
    private String userBToken;

    @BeforeEach
    void cleanState() throws Exception {
        reset(difyClient);
        aiFeedbackRepository.deleteAll();
        aiUsageRecordRepository.deleteAll();
        aiMessageRepository.deleteAll();
        aiJournalAnalysisRepository.deleteAll();
        aiMemoryRepository.deleteAll();
        aiConversationRepository.deleteAll();
        aiRateLimitRepository.deleteAll();
        refreshTokenRepository.deleteAll();
        revokedTokenRepository.deleteAll();
        journalEntryRepository.deleteAll();
        appUserRepository.deleteAll();

        userAToken = signupUser("alice.ai@dailymood.test", "Alice");
        userBToken = signupUser("bob.ai@dailymood.test", "Bob");
    }

    @Test
    void chatValidationPersistenceContinuationFailureAndCrossUserIsolation() throws Exception {
        // Unauthenticated rejected
        mockMvc.perform(post("/api/ai/chat")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"message\":\"Hello\"}"))
                .andExpect(status().isUnauthorized());

        // Blank message rejected
        mockMvc.perform(post("/api/ai/chat")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"message\":\"   \"}"))
                .andExpect(status().isBadRequest());

        // Oversized message rejected (> 200 in test config)
        String longMsg = "x".repeat(250);
        mockMvc.perform(post("/api/ai/chat")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"message\":\"" + longMsg + "\"}"))
                .andExpect(status().isBadRequest());

        // New conversation
        when(difyClient.sendChatMessage(any(), eq("I want to build consistent study habits"), isNull(), anyMap()))
                .thenReturn(new DifyChatResponse(
                        "dify-msg-1",
                        "dify-secret-conv-xyz",
                        "chat",
                        "Try a 25-minute focused study block after breakfast.",
                        new DifyChatResponse.Metadata(new DifyChatResponse.Usage(20, 12, 32, "groq/llama-3.3")),
                        1734861600L
                ));

        MvcResult chat1 = mockMvc.perform(post("/api/ai/chat")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"conversationId\":null,\"message\":\"I want to build consistent study habits\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.answer", is("Try a 25-minute focused study block after breakfast.")))
                .andExpect(jsonPath("$.status", is("SUCCESS")))
                .andExpect(content().string(not(containsString("dify-secret-conv-xyz"))))
                .andReturn();

        JsonNode chat1Json = objectMapper.readTree(chat1.getResponse().getContentAsString());
        String convId = chat1Json.get("conversationId").asText();
        String assistantMsg1Id = chat1Json.get("messageId").asText();

        // Continue existing conversation passes internal difyConversationId to Dify
        when(difyClient.sendChatMessage(any(), eq("How do I stay consistent?"), eq("dify-secret-conv-xyz"), anyMap()))
                .thenReturn(new DifyChatResponse(
                        "dify-msg-2",
                        "dify-secret-conv-xyz",
                        "chat",
                        "Track each completed session and keep distractions out of reach.",
                        null,
                        1734861660L
                ));

        mockMvc.perform(post("/api/ai/chat")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"conversationId\":\"" + convId + "\",\"message\":\"How do I stay consistent?\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.conversationId", is(convId)));

        // Conversation list, messages, rename, archive work cleanly and omit Dify IDs
        mockMvc.perform(get("/api/ai/conversations")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content", hasSize(1)))
                .andExpect(content().string(not(containsString("dify-secret-conv-xyz"))));

        mockMvc.perform(get("/api/ai/conversations/{id}/messages", convId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content", hasSize(4)));

        mockMvc.perform(patch("/api/ai/conversations/{id}", convId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"Study Discipline Plan\",\"status\":\"ARCHIVED\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.title", is("Study Discipline Plan")))
                .andExpect(jsonPath("$.status", is("ARCHIVED")));

        // Cross-user access blocked for User B
        mockMvc.perform(get("/api/ai/conversations/{id}", convId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken))
                .andExpect(status().isNotFound());
        mockMvc.perform(get("/api/ai/conversations/{id}/messages", convId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken))
                .andExpect(status().isNotFound());
        mockMvc.perform(post("/api/ai/chat")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"conversationId\":\"" + convId + "\",\"message\":\"Hijack attempt\"}"))
                .andExpect(status().isNotFound());
        mockMvc.perform(delete("/api/ai/conversations/{id}", convId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken))
                .andExpect(status().isNotFound());

        // Provider failure records FAILED message rather than fake SUCCESS reply
        when(difyClient.sendChatMessage(any(), eq("Trigger failure"), eq("dify-secret-conv-xyz"), anyMap()))
                .thenThrow(new ServiceUnavailableException("Provider temporarily offline."));
        mockMvc.perform(post("/api/ai/chat")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"conversationId\":\"" + convId + "\",\"message\":\"Trigger failure\"}"))
                .andExpect(status().isServiceUnavailable());

        long failedCount = aiMessageRepository
                .findByConversationIdAndUserIdOrderByCreatedAtAsc(UUID.fromString(convId),
                        appUserRepository.findByEmailIgnoreCase("alice.ai@dailymood.test").orElseThrow().getId())
                .stream()
                .filter(m -> m.getStatus() == AiMessageStatus.FAILED)
                .count();
        assertEquals(1, failedCount);

        // Feedback submission & security checks
        mockMvc.perform(post("/api/ai/feedback")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "conversationId": "%s",
                                  "messageId": "%s",
                                  "rating": "HELPFUL",
                                  "comment": "Clear actionable advice."
                                }
                                """.formatted(convId, assistantMsg1Id)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.rating", is("HELPFUL")));

        // Duplicate feedback rejected
        mockMvc.perform(post("/api/ai/feedback")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"messageId\":\"" + assistantMsg1Id + "\",\"rating\":\"NOT_HELPFUL\"}"))
                .andExpect(status().isConflict());

        // User B cannot submit feedback on User A's message
        mockMvc.perform(post("/api/ai/feedback")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"messageId\":\"" + assistantMsg1Id + "\",\"rating\":\"HELPFUL\"}"))
                .andExpect(status().isNotFound());

        // Deleting conversation cleans up feedback, messages, and conversation safely
        mockMvc.perform(delete("/api/ai/conversations/{id}", convId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken))
                .andExpect(status().isNoContent());

        mockMvc.perform(get("/api/ai/conversations/{id}", convId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken))
                .andExpect(status().isNotFound());
    }

    @Test
    void memoryWorkflowEnforcesApprovalActiveStateAndUserIsolation() throws Exception {
        // Create PENDING candidate memory
        MvcResult pendingRes = mockMvc.perform(post("/api/ai/memories")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "memoryType": "GOAL",
                                  "content": "Read 20 pages of technical books daily",
                                  "sourceType": "CHAT"
                                }
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.approvalStatus", is("PENDING")))
                .andReturn();
        String approvedId = objectMapper.readTree(pendingRes.getResponse().getContentAsString()).get("id").asText();

        // Create rejected and deactivated memories (must NEVER be sent to Dify)
        MvcResult rejectedRes = mockMvc.perform(post("/api/ai/memories")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"memoryType\":\"OTHER\",\"content\":\"Rejected secret context\",\"approvalStatus\":\"REJECTED\"}"))
                .andExpect(status().isCreated())
                .andReturn();
        String rejectedId = objectMapper.readTree(rejectedRes.getResponse().getContentAsString()).get("id").asText();

        MvcResult inactiveRes = mockMvc.perform(post("/api/ai/memories")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"memoryType\":\"HABIT\",\"content\":\"Inactive old habit\",\"approvalStatus\":\"APPROVED\"}"))
                .andExpect(status().isCreated())
                .andReturn();
        String inactiveId = objectMapper.readTree(inactiveRes.getResponse().getContentAsString()).get("id").asText();

        mockMvc.perform(patch("/api/ai/memories/{id}", inactiveId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"active\":false}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.active", is(false)));

        // Pending memory is NOT retrieved yet
        when(difyClient.sendChatMessage(any(), any(), any(), anyMap()))
                .thenReturn(new DifyChatResponse("m1", "c1", "chat", "Focus on small wins.", null, 1L));
        mockMvc.perform(post("/api/ai/chat")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"message\":\"Help me with reading\"}"))
                .andExpect(status().isOk());

        verify(difyClient).sendChatMessage(any(), eq("Help me with reading"), isNull(),
                argThat(inputs -> "None saved.".equals(inputs.get("approved_memories"))));

        // Approve and edit memory -> now ONLY approved + active memory is sent
        mockMvc.perform(patch("/api/ai/memories/{id}", approvedId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"approvalStatus\":\"APPROVED\",\"content\":\"Read 25 pages before sleep\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.approvalStatus", is("APPROVED")))
                .andExpect(jsonPath("$.content", is("Read 25 pages before sleep")));

        mockMvc.perform(post("/api/ai/chat")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"message\":\"Give me a reading tip\"}"))
                .andExpect(status().isOk());

        verify(difyClient).sendChatMessage(any(), eq("Give me a reading tip"), isNull(),
                argThat(inputs -> {
                    String ctx = String.valueOf(inputs.get("approved_memories"));
                    return ctx.contains("Read 25 pages before sleep")
                            && !ctx.contains("Rejected secret context")
                            && !ctx.contains("Inactive old habit");
                }));

        // User B cannot edit or delete User A's memory
        mockMvc.perform(patch("/api/ai/memories/{id}", approvedId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"content\":\"Tampered\"}"))
                .andExpect(status().isNotFound());
        mockMvc.perform(delete("/api/ai/memories/{id}", rejectedId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken))
                .andExpect(status().isNotFound());

        mockMvc.perform(delete("/api/ai/memories/{id}", approvedId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken))
                .andExpect(status().isNoContent());
    }

    @Test
    void journalAnalysisPreservesOriginalEntryRefreshesOnChangeAndEnforcesOwnership() throws Exception {
        // User A creates a journal entry
        MvcResult entryRes = mockMvc.perform(post("/api/entries")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "title": "Focused Study Day",
                                  "notes": "Completed two chapters despite feeling tired after work.",
                                  "mood": "Calm",
                                  "category": "Studies",
                                  "journalDate": "2026-12-20",
                                  "status": "Published",
                                  "isPinned": false
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();
        String entryId = objectMapper.readTree(entryRes.getResponse().getContentAsString()).get("id").asText();
        JournalEntry originalBefore = journalEntryRepository.findById(entryId).orElseThrow();
        Instant originalUpdatedAt = originalBefore.getUpdatedAt();

        // User B cannot analyse User A's journal
        mockMvc.perform(post("/api/ai/journal/{entryId}/analyse", entryId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken))
                .andExpect(status().isNotFound());

        when(difyClient.sendChatMessage(any(), any(), isNull(), anyMap()))
                .thenReturn(new DifyChatResponse(
                        "m-j1",
                        "c-j1",
                        "chat",
                        """
                        ```json
                        {
                          "mainThemes": ["Consistent studying", "Energy management"],
                          "possibleEmotions": ["Determination", "Mild fatigue"],
                          "challenges": ["Post-work tiredness"],
                          "achievements": ["Completed two chapters"],
                          "suggestions": ["Take a 10-minute break between work and study"],
                          "followUpQuestion": "What helped you stay focused despite being tired?"
                        }
                        ```
                        """,
                        null,
                        1L
                ));

        // First analysis calls Dify
        mockMvc.perform(post("/api/ai/journal/{entryId}/analyse", entryId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.journalEntryId", is(entryId)))
                .andExpect(jsonPath("$.mainThemes[0]", is("Consistent studying")))
                .andExpect(jsonPath("$.possibleEmotions[0]", is("Determination")))
                .andExpect(jsonPath("$.refreshed", is(true)))
                .andExpect(jsonPath("$.interpretationNotice", containsString("not a clinical")));

        // Original journal remains completely untouched
        JournalEntry originalAfter = journalEntryRepository.findById(entryId).orElseThrow();
        assertEquals(originalBefore.getTitle(), originalAfter.getTitle());
        assertEquals(originalBefore.getNotes(), originalAfter.getNotes());
        assertEquals(originalUpdatedAt, originalAfter.getUpdatedAt());

        // Second call with unchanged entry returns cached result without calling Dify again
        mockMvc.perform(post("/api/ai/journal/{entryId}/analyse", entryId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.refreshed", is(false)));
        verify(difyClient, times(1)).sendChatMessage(any(), any(), isNull(), anyMap());

        // Insufficient evidence when only 1 entry analyzed
        mockMvc.perform(get("/api/ai/journal/insights")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.analyzedEntriesCount", is(1)))
                .andExpect(jsonPath("$.sufficientEvidence", is(false)))
                .andExpect(jsonPath("$.topThemes", hasSize(0)));

        // Force refresh triggers fresh Dify analysis
        mockMvc.perform(post("/api/ai/journal/{entryId}/analyse", entryId)
                        .param("refresh", "true")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.refreshed", is(true)));
        verify(difyClient, times(2)).sendChatMessage(any(), any(), isNull(), anyMap());
    }

    @Test
    void enforcesPerUserAiRateLimitsAndIsolatesUsers() throws Exception {
        when(difyClient.sendChatMessage(any(), any(), any(), anyMap()))
                .thenReturn(new DifyChatResponse("m1", "c1", "chat", "Keep going!", null, 1L));

        for (int i = 0; i < 5; i++) {
            mockMvc.perform(post("/api/ai/chat")
                            .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"message\":\"Rate test " + i + "\"}"))
                    .andExpect(status().isOk());
        }

        // 6th call for User A hits HTTP 429
        mockMvc.perform(post("/api/ai/chat")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"message\":\"Rate test overflow\"}"))
                .andExpect(status().isTooManyRequests());

        // User B still has full quota
        mockMvc.perform(post("/api/ai/chat")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"message\":\"Bob is unaffected\"}"))
                .andExpect(status().isOk());
    }

    private String signupUser(String email, String name) throws Exception {
        MvcResult result = mockMvc.perform(post("/api/auth/signup")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "%s",
                                  "displayName": "%s",
                                  "password": "StrongUser123!"
                                }
                                """.formatted(email, name)))
                .andExpect(status().isCreated())
                .andReturn();
        return objectMapper.readTree(result.getResponse().getContentAsString()).get("accessToken").asText();
    }
}
