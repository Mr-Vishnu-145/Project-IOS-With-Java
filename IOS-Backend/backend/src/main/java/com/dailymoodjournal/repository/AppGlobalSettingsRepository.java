package com.dailymoodjournal.repository;

import com.dailymoodjournal.model.AppGlobalSettings;
import org.springframework.data.jpa.repository.JpaRepository;

public interface AppGlobalSettingsRepository extends JpaRepository<AppGlobalSettings, String> {
}

