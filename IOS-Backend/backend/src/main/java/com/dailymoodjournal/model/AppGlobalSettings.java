package com.dailymoodjournal.model;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "app_global_settings")
public class AppGlobalSettings {

    public static final String DEFAULT_ID = "default";

    @Id
    @Column(name = "id", length = 36, nullable = false, updatable = false)
    private String id = DEFAULT_ID;

    @Column(name = "default_weekly_goal", nullable = false)
    private int defaultWeeklyGoal = 3;

    @Column(name = "min_weekly_goal", nullable = false)
    private int minWeeklyGoal = 1;

    @Column(name = "max_weekly_goal", nullable = false)
    private int maxWeeklyGoal = 7;

    @Column(name = "achievements_enabled", nullable = false)
    private boolean achievementsEnabled = true;

    @Column(name = "memories_enabled", nullable = false)
    private boolean memoriesEnabled = true;

    @Column(name = "calm_corner_enabled", nullable = false)
    private boolean calmCornerEnabled = true;

    @Column(name = "maintenance_banner", length = 280)
    private String maintenanceBanner;

    @Column(name = "updated_by", length = 160)
    private String updatedBy;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt = Instant.now();

    public AppGlobalSettings() {
    }

    public static AppGlobalSettings createDefault() {
        AppGlobalSettings settings = new AppGlobalSettings();
        settings.id = DEFAULT_ID;
        settings.defaultWeeklyGoal = 3;
        settings.minWeeklyGoal = 1;
        settings.maxWeeklyGoal = 7;
        settings.achievementsEnabled = true;
        settings.memoriesEnabled = true;
        settings.calmCornerEnabled = true;
        settings.maintenanceBanner = null;
        settings.updatedBy = "system";
        settings.updatedAt = Instant.now();
        return settings;
    }

    public String getId() {
        return id;
    }

    public void setId(String id) {
        this.id = id;
    }

    public int getDefaultWeeklyGoal() {
        return defaultWeeklyGoal;
    }

    public void setDefaultWeeklyGoal(int defaultWeeklyGoal) {
        this.defaultWeeklyGoal = defaultWeeklyGoal;
    }

    public int getMinWeeklyGoal() {
        return minWeeklyGoal;
    }

    public void setMinWeeklyGoal(int minWeeklyGoal) {
        this.minWeeklyGoal = minWeeklyGoal;
    }

    public int getMaxWeeklyGoal() {
        return maxWeeklyGoal;
    }

    public void setMaxWeeklyGoal(int maxWeeklyGoal) {
        this.maxWeeklyGoal = maxWeeklyGoal;
    }

    public boolean isAchievementsEnabled() {
        return achievementsEnabled;
    }

    public void setAchievementsEnabled(boolean achievementsEnabled) {
        this.achievementsEnabled = achievementsEnabled;
    }

    public boolean isMemoriesEnabled() {
        return memoriesEnabled;
    }

    public void setMemoriesEnabled(boolean memoriesEnabled) {
        this.memoriesEnabled = memoriesEnabled;
    }

    public boolean isCalmCornerEnabled() {
        return calmCornerEnabled;
    }

    public void setCalmCornerEnabled(boolean calmCornerEnabled) {
        this.calmCornerEnabled = calmCornerEnabled;
    }

    public String getMaintenanceBanner() {
        return maintenanceBanner;
    }

    public void setMaintenanceBanner(String maintenanceBanner) {
        this.maintenanceBanner = maintenanceBanner;
    }

    public String getUpdatedBy() {
        return updatedBy;
    }

    public void setUpdatedBy(String updatedBy) {
        this.updatedBy = updatedBy;
    }

    public Instant getUpdatedAt() {
        return updatedAt;
    }

    public void setUpdatedAt(Instant updatedAt) {
        this.updatedAt = updatedAt;
    }
}

