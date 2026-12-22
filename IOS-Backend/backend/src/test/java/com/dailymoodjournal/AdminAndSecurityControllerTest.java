package com.dailymoodjournal;

import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.AppUser;
import com.dailymoodjournal.model.Role;
import com.dailymoodjournal.repository.AppGlobalSettingsRepository;
import com.dailymoodjournal.repository.AppUserRepository;
import com.dailymoodjournal.repository.AuditLogRepository;
import com.dailymoodjournal.repository.CalmActivityRepository;
import com.dailymoodjournal.repository.JournalEntryRepository;
import com.dailymoodjournal.repository.ManagedPromptRepository;
import com.dailymoodjournal.repository.ReflectionResponseRepository;
import com.dailymoodjournal.repository.RevokedTokenRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.is;
import static org.hamcrest.Matchers.not;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
class AdminAndSecurityControllerTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private AppUserRepository userRepository;

    @Autowired
    private JournalEntryRepository journalRepository;

    @Autowired
    private ReflectionResponseRepository reflectionRepository;

    @Autowired
    private ManagedPromptRepository promptRepository;

    @Autowired
    private CalmActivityRepository calmRepository;

    @Autowired
    private AppGlobalSettingsRepository settingsRepository;

    @Autowired
    private AuditLogRepository auditLogRepository;

    @Autowired
    private RevokedTokenRepository revokedTokenRepository;

    @Autowired
    private PasswordEncoder passwordEncoder;

    private String adminToken;
    private AppUser adminUser;

    @BeforeEach
    void setupCleanState() throws Exception {
        auditLogRepository.deleteAll();
        revokedTokenRepository.deleteAll();
        reflectionRepository.deleteAll();
        journalRepository.deleteAll();
        promptRepository.deleteAll();
        calmRepository.deleteAll();
        settingsRepository.deleteAll();
        userRepository.deleteAll();

        adminUser = userRepository.save(new AppUser(
                "admin@dailymood.test",
                "Test Admin",
                passwordEncoder.encode("StrongAdminPass123!"),
                Role.ADMIN,
                AccountStatus.ACTIVE
        ));

        adminToken = loginAndExtractToken("admin@dailymood.test", "StrongAdminPass123!");
    }

    @Test
    void unauthenticatedAndOrdinaryUsersCannotAccessAdminEndpointsOrEscalateRole() throws Exception {
        // Unauthenticated visitor rejected with 401
        mockMvc.perform(get("/api/admin/dashboard"))
                .andExpect(status().isUnauthorized());

        mockMvc.perform(get("/api/admin/users"))
                .andExpect(status().isUnauthorized());

        // Registration attempting to self-assign ADMIN role is forced to USER
        MvcResult regResult = mockMvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "ordinary@dailymood.test",
                                  "displayName": "Ordinary User",
                                  "password": "UserPass123!",
                                  "role": "ADMIN"
                                }
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.user.role", is("USER")))
                .andReturn();

        String userToken = objectMapper.readTree(regResult.getResponse().getContentAsString())
                .get("accessToken").asText();

        // Ordinary user cannot access any admin endpoint -> 403 Forbidden
        mockMvc.perform(get("/api/admin/dashboard")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userToken))
                .andExpect(status().isForbidden());

        mockMvc.perform(get("/api/admin/users")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userToken))
                .andExpect(status().isForbidden());

        mockMvc.perform(post("/api/admin/prompts")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "category": "Gratitude",
                                  "question": "Attempted unauthorized prompt creation?"
                                }
                                """))
                .andExpect(status().isForbidden());

        mockMvc.perform(get("/api/admin/audit-logs")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userToken))
                .andExpect(status().isForbidden());
    }

    @Test
    void userDataIsolationAndLogoutTokenRevocation() throws Exception {
        String userAToken = registerUser("alice@dailymood.test", "Alice");
        String userBToken = registerUser("bob@dailymood.test", "Bob");

        // Alice creates a private journal entry
        MvcResult aliceEntry = mockMvc.perform(post("/api/entries")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "title": "Alice Secret Journal Title",
                                  "notes": "Alice very private reflection content.",
                                  "mood": "Calm",
                                  "category": "Personal",
                                  "journalDate": "2026-12-05",
                                  "status": "Published",
                                  "isPinned": false
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();
        String aliceEntryId = objectMapper.readTree(aliceEntry.getResponse().getContentAsString()).get("id").asText();

        // Bob cannot see Alice's entry in list or detail
        mockMvc.perform(get("/api/entries")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(0)));

        mockMvc.perform(get("/api/entries/{id}", aliceEntryId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken))
                .andExpect(status().isNotFound());

        mockMvc.perform(delete("/api/entries/{id}", aliceEntryId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userBToken))
                .andExpect(status().isNotFound());

        // Admin endpoints must NOT expose private journal title or notes
        mockMvc.perform(get("/api/admin/dashboard")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalJournalEntries", is(1)))
                .andExpect(jsonPath("$.privacySuppressedSmallGroups", is(true)))
                .andExpect(content().string(not(containsString("Alice Secret Journal Title"))))
                .andExpect(content().string(not(containsString("Alice very private reflection content"))));

        mockMvc.perform(get("/api/admin/analytics")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.privacySuppressedSmallGroups", is(true)))
                .andExpect(jsonPath("$.moodDistribution", hasSize(0)));

        // Logout revokes token immediately
        mockMvc.perform(post("/api/auth/logout")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken))
                .andExpect(status().isNoContent());

        mockMvc.perform(get("/api/auth/me")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userAToken))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void adminUserSuspensionSelfProtectionAndAuditImmutability() throws Exception {
        String userToken = registerUser("suspended.user@dailymood.test", "Target User");
        AppUser target = userRepository.findByEmailIgnoreCase("suspended.user@dailymood.test").orElseThrow();

        // Admin cannot suspend themselves
        mockMvc.perform(patch("/api/admin/users/{id}/status", adminUser.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"status\":\"SUSPENDED\"}"))
                .andExpect(status().isBadRequest());

        // Admin suspends target user
        mockMvc.perform(patch("/api/admin/users/{id}/status", target.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"status\":\"SUSPENDED\",\"reason\":\"Policy review\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status", is("SUSPENDED")));

        // Suspended user's existing JWT is rejected and login is blocked with 403
        mockMvc.perform(get("/api/auth/me")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + userToken))
                .andExpect(status().isUnauthorized());

        mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"suspended.user@dailymood.test\",\"password\":\"UserPass123!\"}"))
                .andExpect(status().isForbidden());

        // Reactivate user
        mockMvc.perform(patch("/api/admin/users/{id}/status", target.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"status\":\"ACTIVE\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status", is("ACTIVE")));

        // Audit logs recorded and cannot be modified or deleted
        mockMvc.perform(get("/api/admin/audit-logs")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken)
                        .param("action", "SUSPEND_USER"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content", hasSize(1)))
                .andExpect(jsonPath("$.content[0].resourceId", is(target.getId())));

        mockMvc.perform(delete("/api/admin/audit-logs")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken))
                .andExpect(status().isForbidden());
    }

    @Test
    void adminPromptCalmAndSettingsCrudWithPublicFeedIsolation() throws Exception {
        // Create a DRAFT prompt and a PUBLISHED prompt
        MvcResult draftPrompt = mockMvc.perform(post("/api/admin/prompts")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "category": "Gratitude",
                                  "question": "Draft prompt should remain hidden from public feed.",
                                  "status": "Draft",
                                  "displayOrder": 1
                                }
                                """))
                .andExpect(status().isCreated())
                .andReturn();
        String draftId = objectMapper.readTree(draftPrompt.getResponse().getContentAsString()).get("id").asText();

        mockMvc.perform(post("/api/admin/prompts")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "category": "Self-Growth",
                                  "question": "What habit supported your focus today?",
                                  "status": "Published",
                                  "displayOrder": 2
                                }
                                """))
                .andExpect(status().isCreated());

        // Public iOS feed returns ONLY published prompts
        mockMvc.perform(get("/api/content/prompts"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(1)))
                .andExpect(jsonPath("$[0].question", is("What habit supported your focus today?")));

        // Publish the draft prompt -> now 2 appear on public feed
        mockMvc.perform(patch("/api/admin/prompts/{id}/status", draftId)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"status\":\"Published\"}"))
                .andExpect(status().isOk());

        mockMvc.perform(get("/api/content/prompts"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(2)));

        // Calm Corner rejects medical claims and invalid duration
        mockMvc.perform(post("/api/admin/calm")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "activityType": "Breathing",
                                  "title": "Too Short",
                                  "instructions": "Breathe slowly for ten seconds.",
                                  "durationSeconds": 10,
                                  "status": "Published"
                                }
                                """))
                .andExpect(status().isBadRequest());

        mockMvc.perform(post("/api/admin/calm")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "activityType": "Mindfulness",
                                  "title": "Unsafe Claim",
                                  "instructions": "This exercise will cure depression in two minutes.",
                                  "durationSeconds": 120,
                                  "status": "Published"
                                }
                                """))
                .andExpect(status().isBadRequest());

        mockMvc.perform(post("/api/admin/calm")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "activityType": "Breathing",
                                  "title": "Gentle Evening Breath",
                                  "instructions": "Inhale for 4 seconds, pause gently, and exhale for 6 seconds.",
                                  "durationSeconds": 120,
                                  "status": "Published"
                                }
                                """))
                .andExpect(status().isCreated());

        mockMvc.perform(get("/api/content/calm"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(1)))
                .andExpect(jsonPath("$[0].title", is("Gentle Evening Breath")));

        // Update global settings and verify public config feed
        mockMvc.perform(put("/api/admin/settings")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "defaultWeeklyGoal": 4,
                                  "minWeeklyGoal": 1,
                                  "maxWeeklyGoal": 7,
                                  "achievementsEnabled": true,
                                  "memoriesEnabled": true,
                                  "calmCornerEnabled": true,
                                  "maintenanceBanner": "Welcome to calm reflection."
                                }
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.defaultWeeklyGoal", is(4)));

        mockMvc.perform(get("/api/admin/settings")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + adminToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.updatedBy", is("admin@dailymood.test")));

        mockMvc.perform(get("/api/content/config"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.defaultWeeklyGoal", is(4)))
                .andExpect(jsonPath("$.maintenanceBanner", is("Welcome to calm reflection.")))
                .andExpect(jsonPath("$.updatedBy").doesNotExist())
                .andExpect(content().string(not(containsString("admin@dailymood.test"))));
    }

    private String registerUser(String email, String name) throws Exception {
        MvcResult res = mockMvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "%s",
                                  "displayName": "%s",
                                  "password": "UserPass123!"
                                }
                                """.formatted(email, name)))
                .andExpect(status().isCreated())
                .andReturn();
        return objectMapper.readTree(res.getResponse().getContentAsString()).get("accessToken").asText();
    }

    private String loginAndExtractToken(String email, String password) throws Exception {
        MvcResult res = mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {
                                  "email": "%s",
                                  "password": "%s"
                                }
                                """.formatted(email, password)))
                .andExpect(status().isOk())
                .andReturn();
        JsonNode node = objectMapper.readTree(res.getResponse().getContentAsString());
        return node.get("accessToken").asText();
    }
}
