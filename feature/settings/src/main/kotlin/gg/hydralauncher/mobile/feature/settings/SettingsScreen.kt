package gg.hydralauncher.mobile.feature.settings

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import gg.hydralauncher.mobile.core.designsystem.component.Avatar
import gg.hydralauncher.mobile.core.designsystem.component.HydraCard
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.HydraSwitch
import gg.hydralauncher.mobile.core.designsystem.component.HydraTopAppBar
import gg.hydralauncher.mobile.core.designsystem.component.NetworkImage
import gg.hydralauncher.mobile.core.designsystem.component.Overline
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.AccountPage
import gg.hydralauncher.mobile.core.model.CommentsPolicy
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.TrailerAutoplay
import gg.hydralauncher.mobile.core.model.UserSettings
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.LegalLinks
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import gg.hydralauncher.mobile.core.ui.ScrollToTopOnTabReselect
import gg.hydralauncher.mobile.core.ui.avatarColor
import gg.hydralauncher.mobile.core.ui.avatarImageUrl
import gg.hydralauncher.mobile.core.ui.sharedAvatar
import java.text.DateFormat
import java.util.Date

@Composable
internal fun SettingsScreen(
    onMyProfileClick: (me: UserSummary) -> Unit,
    onBlockedUsersClick: () -> Unit,
    onCloudSavesClick: () -> Unit,
    viewModel: SettingsViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    LaunchedEffect(viewModel) {
        viewModel.saved.collect { saved ->
            snackbar.showSnackbar(resources.getString(if (saved) R.string.settings_saved else R.string.settings_save_failed))
        }
    }
    LaunchedEffect(viewModel) {
        viewModel.accountUpdated.collect { snackbar.showSnackbar(resources.getString(R.string.settings_account_updated)) }
    }
    LaunchedEffect(viewModel) {
        viewModel.accountPageFailed.collect { snackbar.showSnackbar(resources.getString(R.string.settings_account_page_failed)) }
    }
    val accountUpdate by viewModel.accountUpdate.collectAsStateWithLifecycle()
    accountUpdate?.let { update ->
        AccountUpdateSheet(
            url = update.url,
            title = stringResource(
                when (update.page) {
                    AccountPage.Email -> R.string.settings_update_email
                    AccountPage.Password -> R.string.settings_update_password
                    AccountPage.Delete -> R.string.settings_delete_account
                },
            ),
            isAuthHost = viewModel::isAuthHost,
            isDone = viewModel::isAccountUpdatedCallback,
            onDone = viewModel::onAccountPageDone,
            onClose = viewModel::closeAccountPage,
        )
    }
    SettingsContent(
        uiState = uiState,
        onMyProfileClick = onMyProfileClick,
        onPrivacyChange = { change ->
            when (change) {
                is PrivacyChange.Profile -> viewModel.setProfileVisibility(change.visibility)
                is PrivacyChange.Souvenirs -> viewModel.setSouvenirsVisibility(change.visibility)
                is PrivacyChange.Screenshots -> viewModel.setScreenshotsVisibility(change.visibility)
                is PrivacyChange.Comments -> viewModel.setScreenshotCommentsPolicy(change.policy)
                is PrivacyChange.CloudGifts -> viewModel.setAllowCloudGifts(change.allow)
            }
        },
        onBlockedUsersClick = onBlockedUsersClick,
        onCloudSavesClick = onCloudSavesClick,
        onAutoplayChange = viewModel::setAutoplayTrailers,
        onDisplayChange = { change ->
            when (change) {
                is DisplayChange.SensitiveScreenshots -> viewModel.setShowSensitiveScreenshots(change.enabled)
                is DisplayChange.HiddenAchievements -> viewModel.setShowHiddenAchievementDescriptions(change.enabled)
                is DisplayChange.CommunityScreenshots -> viewModel.setHideCommunityScreenshots(change.enabled)
                is DisplayChange.ClassicsBookmark -> viewModel.setHideClassicsBookmark(change.enabled)
                is DisplayChange.ClassicsHeroLayout -> viewModel.setClassicsUseHeroLayout(change.enabled)
                is DisplayChange.MatureContentAlert -> viewModel.setDisableMatureContentAlert(change.enabled)
            }
        },
        onSignOut = viewModel::signOut,
        onAccountPage = viewModel::openAccountPage,
    )
}

internal sealed interface PrivacyChange {
    data class Profile(val visibility: ProfileVisibility) : PrivacyChange
    data class Souvenirs(val visibility: ProfileVisibility) : PrivacyChange
    data class Screenshots(val visibility: ProfileVisibility) : PrivacyChange
    data class Comments(val policy: CommentsPolicy) : PrivacyChange
    data class CloudGifts(val allow: Boolean) : PrivacyChange
}

internal sealed interface DisplayChange {
    val enabled: Boolean

    data class SensitiveScreenshots(override val enabled: Boolean) : DisplayChange
    data class HiddenAchievements(override val enabled: Boolean) : DisplayChange
    data class CommunityScreenshots(override val enabled: Boolean) : DisplayChange
    data class ClassicsBookmark(override val enabled: Boolean) : DisplayChange
    data class ClassicsHeroLayout(override val enabled: Boolean) : DisplayChange
    data class MatureContentAlert(override val enabled: Boolean) : DisplayChange
}

private enum class PrivacyDialog { Profile, Souvenirs, Screenshots, Comments }

private val TrailerAutoplay.label: String
    @Composable get() = stringResource(
        when (this) {
            TrailerAutoplay.Off -> R.string.settings_autoplay_trailers_off
            TrailerAutoplay.WifiOnly -> R.string.settings_autoplay_trailers_wifi
            TrailerAutoplay.Always -> R.string.settings_autoplay_trailers_always
        },
    )

@Composable
internal fun SettingsContent(
    uiState: SettingsUiState,
    onMyProfileClick: (me: UserSummary) -> Unit,
    onPrivacyChange: (PrivacyChange) -> Unit,
    onBlockedUsersClick: () -> Unit,
    onSignOut: () -> Unit,
    onCloudSavesClick: () -> Unit = {},
    onDisplayChange: (DisplayChange) -> Unit = {},
    onAccountPage: (AccountPage) -> Unit = {},
    onAutoplayChange: (TrailerAutoplay) -> Unit = {},
) {
    val uriHandler = LocalUriHandler.current
    var openDialog by rememberSaveable { mutableStateOf<PrivacyDialog?>(null) }
    var autoplayDialogOpen by rememberSaveable { mutableStateOf(false) }
    var showSignOutDialog by rememberSaveable { mutableStateOf(false) }


    Box(Modifier.fillMaxSize().background(HydraColors.Background)) {
        // Pinned behind the list: the list scrolls over it, it never moves.
        AsciiBannerBackdrop(Modifier.align(Alignment.BottomCenter))
        Column(Modifier.fillMaxSize()) {
            HydraTopAppBar(title = stringResource(R.string.settings_title))
            when (uiState) {
                SettingsUiState.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = HydraColors.Muted)
                }
                is SettingsUiState.Success -> {
                    val settings = uiState.settings
                    val listState = rememberLazyListState()
                    ScrollToTopOnTabReselect(listState)
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        state = listState,
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
                    ) {
                        if (uiState.signedIn) {
                            item {
                                AccountCard(
                                    me = uiState.me,
                                    title = uiState.me.displayName,
                                    subtitle = settings.username?.let { stringResource(R.string.settings_username_handle, it) }
                                        ?: stringResource(R.string.settings_view_profile),
                                    bannerUrl = uiState.bannerUrl,
                                    onClick = { onMyProfileClick(uiState.me) },
                                )
                            }
                            item {
                                CloudCard(
                                    settings = settings,
                                    onClick = onCloudSavesClick,
                                    modifier = Modifier.padding(top = 12.dp),
                                )
                            }

                            item { GroupTitle(stringResource(R.string.settings_section_account)) }
                            item {
                                HydraCard(Modifier.fillMaxWidth()) {
                                    SettingsRow(
                                        icon = HydraIcons.Mail,
                                        title = stringResource(R.string.settings_update_email),
                                        subtitle = settings.email ?: stringResource(R.string.settings_no_email),
                                        onClick = { onAccountPage(AccountPage.Email) },
                                    )
                                    HydraDivider()
                                    SettingsRow(
                                        icon = HydraIcons.Key,
                                        title = stringResource(R.string.settings_update_password),
                                        onClick = { onAccountPage(AccountPage.Password) },
                                    )
                                    HydraDivider()
                                    SettingsRow(
                                        icon = HydraIcons.Trash,
                                        title = stringResource(R.string.settings_delete_account),
                                        subtitle = stringResource(R.string.settings_delete_account_subtitle),
                                        onClick = { onAccountPage(AccountPage.Delete) },
                                    )
                                }
                            }
                            item { GroupTitle(stringResource(R.string.settings_section_privacy)) }
                            item {
                                HydraCard(Modifier.fillMaxWidth()) {
                                    SettingsRow(
                                        icon = HydraIcons.Globe,
                                        title = stringResource(R.string.settings_profile_visibility),
                                        trailingText = settings.profileVisibility.label,
                                        onClick = { openDialog = PrivacyDialog.Profile },
                                    )
                                    HydraDivider()
                                    SettingsRow(
                                        icon = HydraIcons.Trophy,
                                        title = stringResource(R.string.settings_souvenirs_visibility),
                                        trailingText = settings.souvenirsVisibility?.label,
                                        onClick = { openDialog = PrivacyDialog.Souvenirs },
                                    )
                                    settings.screenshotsVisibility?.let { visibility ->
                                        HydraDivider()
                                        SettingsRow(
                                            icon = HydraIcons.Image,
                                            title = stringResource(R.string.settings_screenshots_visibility),
                                            trailingText = visibility.label,
                                            onClick = { openDialog = PrivacyDialog.Screenshots },
                                        )
                                    }
                                    settings.screenshotCommentsPolicy?.let { policy ->
                                        HydraDivider()
                                        SettingsRow(
                                            icon = HydraIcons.Message,
                                            title = stringResource(R.string.settings_screenshot_comments),
                                            trailingText = stringResource(policy.labelRes),
                                            onClick = { openDialog = PrivacyDialog.Comments },
                                        )
                                    }
                                    HydraDivider()
                                    SettingsSwitchRow(
                                        icon = HydraIcons.Gift,
                                        title = stringResource(R.string.settings_allow_cloud_gifts),
                                        subtitle = stringResource(R.string.settings_allow_cloud_gifts_subtitle),
                                        checked = settings.allowCloudGifts,
                                        onCheckedChange = { onPrivacyChange(PrivacyChange.CloudGifts(it)) },
                                    )
                                    HydraDivider()
                                    SettingsRow(
                                        icon = HydraIcons.Ban,
                                        title = stringResource(R.string.settings_blocked_users),
                                        onClick = onBlockedUsersClick,
                                    )
                                }
                            }
                        }

                        item { GroupTitle(stringResource(R.string.settings_section_content)) }
                        item {
                            val display = uiState.display
                            HydraCard(Modifier.fillMaxWidth()) {
                                SettingsSwitchRow(
                                    icon = HydraIcons.Trophy,
                                    title = stringResource(R.string.settings_hidden_achievements),
                                    subtitle = stringResource(R.string.settings_hidden_achievements_subtitle),
                                    checked = display.showHiddenAchievementDescriptions,
                                    onCheckedChange = { onDisplayChange(DisplayChange.HiddenAchievements(it)) },
                                )
                                HydraDivider()
                                SettingsRow(
                                    icon = HydraIcons.Play,
                                    title = stringResource(R.string.settings_autoplay_trailers),
                                    subtitle = display.autoplayTrailers.label,
                                    onClick = { autoplayDialogOpen = true },
                                )
                                HydraDivider()
                                SettingsSwitchRow(
                                    icon = HydraIcons.EyeOff,
                                    title = stringResource(R.string.settings_disable_mature_alert),
                                    subtitle = stringResource(R.string.settings_disable_mature_alert_subtitle),
                                    checked = display.disableMatureContentAlert,
                                    onCheckedChange = { onDisplayChange(DisplayChange.MatureContentAlert(it)) },
                                )
                                if (uiState.screenshotsEnabled) {
                                    HydraDivider()
                                    SettingsSwitchRow(
                                        icon = HydraIcons.Eye,
                                        title = stringResource(R.string.settings_sensitive_screenshots),
                                        subtitle = stringResource(R.string.settings_sensitive_screenshots_subtitle),
                                        checked = display.showSensitiveScreenshots,
                                        onCheckedChange = { onDisplayChange(DisplayChange.SensitiveScreenshots(it)) },
                                    )
                                    HydraDivider()
                                    SettingsSwitchRow(
                                        icon = HydraIcons.Image,
                                        title = stringResource(R.string.settings_hide_community_screenshots),
                                        subtitle = stringResource(R.string.settings_hide_community_screenshots_subtitle),
                                        checked = display.hideCommunityScreenshots,
                                        onCheckedChange = { onDisplayChange(DisplayChange.CommunityScreenshots(it)) },
                                    )
                                }
                            }
                        }

                        item { GroupTitle(stringResource(R.string.settings_section_classics)) }
                        item {
                            val display = uiState.display
                            HydraCard(Modifier.fillMaxWidth()) {
                                SettingsSwitchRow(
                                    icon = HydraIcons.Palette,
                                    title = stringResource(R.string.settings_hide_classics_bookmark),
                                    subtitle = stringResource(R.string.settings_hide_classics_bookmark_subtitle),
                                    checked = display.hideClassicsBookmark,
                                    onCheckedChange = { onDisplayChange(DisplayChange.ClassicsBookmark(it)) },
                                )
                                HydraDivider()
                                SettingsSwitchRow(
                                    icon = HydraIcons.Image,
                                    title = stringResource(R.string.settings_classics_hero_layout),
                                    subtitle = stringResource(R.string.settings_classics_hero_layout_subtitle),
                                    checked = display.classicsUseHeroLayout,
                                    onCheckedChange = { onDisplayChange(DisplayChange.ClassicsHeroLayout(it)) },
                                )
                            }
                        }

                        item { GroupTitle(stringResource(R.string.settings_section_app)) }
                        item {
                            HydraCard(Modifier.fillMaxWidth()) {
                                SettingsRow(
                                    icon = HydraIcons.Info,
                                    title = stringResource(R.string.settings_about),
                                    subtitle = stringResource(R.string.settings_version, settings.appVersion),
                                    showChevron = false,
                                    onClick = null,
                                )
                                HydraDivider()
                                SettingsRow(
                                    icon = HydraIcons.Lock,
                                    title = stringResource(R.string.settings_privacy_policy),
                                    trailingIcon = HydraIcons.ExternalLink,
                                    onClick = { runCatching { uriHandler.openUri(LegalLinks.privacyPolicy()) } },
                                )
                                HydraDivider()
                                SettingsRow(
                                    icon = HydraIcons.Clipboard,
                                    title = stringResource(R.string.settings_terms_of_use),
                                    trailingIcon = HydraIcons.ExternalLink,
                                    onClick = { runCatching { uriHandler.openUri(LegalLinks.termsOfUse()) } },
                                )
                                HydraDivider()
                                Text(
                                    stringResource(R.string.settings_trademark_notice),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = HydraColors.Secondary,
                                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                                )
                            }
                        }

                        item {
                            OutlinedButton(
                                onClick = { showSignOutDialog = true },
                                modifier = Modifier.padding(top = 24.dp).fillMaxWidth().height(48.dp),
                                shape = RoundedCornerShape(8.dp),
                                border = BorderStroke(1.dp, HydraColors.Border),
                                colors = ButtonDefaults.outlinedButtonColors(
                                    // Opaque so the banner backdrop never shows through the label on short screens.
                                    containerColor = HydraColors.Background,
                                    contentColor = HydraColors.ErrorText,
                                ),
                            ) {
                                Icon(
                                    HydraIcons.LogOut,
                                    contentDescription = null,
                                    modifier = Modifier.size(18.dp),
                                )
                                Text(
                                    stringResource(R.string.settings_sign_out),
                                    style = MaterialTheme.typography.labelLarge,
                                    modifier = Modifier.padding(start = 10.dp),
                                )
                            }
                        }
                    }

                    if (uiState.signedIn) {
                        val dismiss = { openDialog = null }
                        val visibilityOptions = ProfileVisibility.entries.map { it to it.label }
                        when (openDialog) {
                            PrivacyDialog.Profile -> ChoiceDialog(
                                title = stringResource(R.string.settings_profile_visibility),
                                options = visibilityOptions,
                                current = settings.profileVisibility,
                                onSelect = {
                                    onPrivacyChange(PrivacyChange.Profile(it))
                                    dismiss()
                                },
                                onDismiss = dismiss,
                            )
                            PrivacyDialog.Souvenirs -> ChoiceDialog(
                                title = stringResource(R.string.settings_souvenirs_visibility),
                                options = visibilityOptions,
                                current = settings.souvenirsVisibility,
                                onSelect = {
                                    onPrivacyChange(PrivacyChange.Souvenirs(it))
                                    dismiss()
                                },
                                onDismiss = dismiss,
                            )
                            PrivacyDialog.Screenshots -> ChoiceDialog(
                                title = stringResource(R.string.settings_screenshots_visibility),
                                options = visibilityOptions,
                                current = settings.screenshotsVisibility ?: ProfileVisibility.Public,
                                onSelect = {
                                    onPrivacyChange(PrivacyChange.Screenshots(it))
                                    dismiss()
                                },
                                onDismiss = dismiss,
                            )
                            PrivacyDialog.Comments -> ChoiceDialog(
                                title = stringResource(R.string.settings_screenshot_comments),
                                options = CommentsPolicy.entries.map { it to stringResource(it.labelRes) },
                                current = settings.screenshotCommentsPolicy ?: CommentsPolicy.Everyone,
                                onSelect = {
                                    onPrivacyChange(PrivacyChange.Comments(it))
                                    dismiss()
                                },
                                onDismiss = dismiss,
                            )
                            null -> Unit
                        }
                    }
                }
            }
        }
    }

    if (autoplayDialogOpen) {
        val close = { autoplayDialogOpen = false }
        ChoiceDialog(
            title = stringResource(R.string.settings_autoplay_trailers),
            options = TrailerAutoplay.entries.map { it to it.label },
            current = (uiState as? SettingsUiState.Success)?.display?.autoplayTrailers,
            onSelect = {
                onAutoplayChange(it)
                close()
            },
            onDismiss = close,
        )
    }

    if (showSignOutDialog) {
        AlertDialog(
            onDismissRequest = { showSignOutDialog = false },
            containerColor = HydraColors.SurfaceHigh,
            titleContentColor = HydraColors.Muted,
            textContentColor = HydraColors.Body,
            title = { Text(stringResource(R.string.settings_sign_out_title)) },
            text = { Text(stringResource(R.string.settings_sign_out_text)) },
            confirmButton = {
                TextButton(onClick = {
                    showSignOutDialog = false
                    onSignOut()
                }) { Text(stringResource(R.string.settings_sign_out), color = HydraColors.ErrorText) }
            },
            dismissButton = {
                TextButton(onClick = { showSignOutDialog = false }) {
                    Text(stringResource(R.string.settings_cancel), color = HydraColors.Muted)
                }
            },
        )
    }
}

@Composable
private fun AccountCard(me: UserSummary, title: String, subtitle: String, bannerUrl: String?, onClick: () -> Unit) {
    HydraCard(Modifier.fillMaxWidth(), onClick = onClick) {
        Box(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
            if (bannerUrl != null) {
                NetworkImage(url = bannerUrl, contentDescription = null, modifier = Modifier.matchParentSize())
                Box(Modifier.matchParentSize().background(AccountBannerScrim))
            }
            Row(
                modifier = Modifier.fillMaxWidth().padding(16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Avatar(me.displayName, avatarColor(me), Modifier.sharedAvatar(me.id), size = 48.dp, imageUrl = me.avatarImageUrl)
                Column(Modifier.weight(1f)) {
                    Text(
                        title,
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(subtitle, style = MaterialTheme.typography.bodySmall, color = if (bannerUrl != null) HydraColors.Body else HydraColors.Secondary)
                }
                Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(20.dp))
            }
        }
    }
}

private val AccountBannerScrim = Brush.horizontalGradient(
    0f to HydraColors.SurfaceLow,
    0.45f to HydraColors.SurfaceLow.copy(alpha = 0.85f),
    1f to HydraColors.SurfaceLow.copy(alpha = 0.35f),
)

@Composable
private fun CloudCard(
    settings: UserSettings,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(8.dp)
    val subscribed = settings.cloud?.active == true
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .background(HydraColors.SurfaceLow)
            .border(1.dp, HydraColors.Border, shape)
            .then(if (subscribed) Modifier.clickable(onClick = onClick) else Modifier)
            .heightIn(min = 64.dp)
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Icon(HydraIcons.HydraLogo, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(width = 22.dp, height = 20.dp))
        Column(Modifier.weight(1f)) {
            Text(stringResource(R.string.settings_hydra_cloud), style = MaterialTheme.typography.bodyLarge.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold))
            val cloud = settings.cloud
            val date = cloud?.let { DateFormat.getDateInstance(DateFormat.MEDIUM).format(Date(it.expiresAt)) }
            val subtitle = when {
                cloud == null -> stringResource(R.string.settings_cloud_not_subscribed)
                cloud.renewing -> stringResource(R.string.settings_cloud_renews_on, date.orEmpty())
                cloud.active -> stringResource(R.string.settings_cloud_active_until, date.orEmpty())
                else -> stringResource(R.string.settings_cloud_expired_on, date.orEmpty())
            }
            Text(subtitle, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        }
        if (subscribed) {
            Icon(HydraIcons.ChevronRight, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
private fun GroupTitle(text: String) {
    Overline(text, modifier = Modifier.padding(start = 4.dp, top = 24.dp, bottom = 8.dp))
}

@Composable
private fun SettingsRow(
    icon: ImageVector,
    title: String,
    onClick: (() -> Unit)?,
    subtitle: String? = null,
    trailingText: String? = null,
    showChevron: Boolean = true,
    trailingIcon: ImageVector = HydraIcons.ChevronRight,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = if (subtitle != null) 64.dp else 56.dp)
            .then(if (onClick != null) Modifier.clickable(role = Role.Button, onClick = onClick) else Modifier)
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(20.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge)
            if (subtitle != null) Text(subtitle, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        }
        if (trailingText != null) Text(trailingText, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        if (showChevron) Icon(trailingIcon, contentDescription = null, tint = HydraColors.Secondary, modifier = Modifier.size(18.dp))
    }
}

@Composable
private fun SettingsSwitchRow(
    icon: ImageVector,
    title: String,
    subtitle: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 64.dp)
            .toggleable(value = checked, role = Role.Switch, onValueChange = onCheckedChange)
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Icon(icon, contentDescription = null, tint = HydraColors.Body, modifier = Modifier.size(20.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge)
            Text(subtitle, style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary)
        }
        HydraSwitch(checked = checked, onCheckedChange = null)
    }
}

private val CommentsPolicy.labelRes: Int
    get() = when (this) {
        CommentsPolicy.Everyone -> R.string.settings_comments_everyone
        CommentsPolicy.Friends -> R.string.settings_comments_friends
        CommentsPolicy.Nobody -> R.string.settings_comments_nobody
    }

@Composable
private fun <T> ChoiceDialog(
    title: String,
    options: List<Pair<T, String>>,
    current: T?,
    onSelect: (T) -> Unit,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = HydraColors.SurfaceHigh,
        titleContentColor = HydraColors.Muted,
        title = { Text(title) },
        text = {
            Column {
                options.forEach { (option, label) ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .selectable(selected = option == current, role = Role.RadioButton, onClick = { onSelect(option) }),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        RadioButton(
                            selected = option == current,
                            onClick = null,
                            colors = RadioButtonDefaults.colors(selectedColor = HydraColors.Muted, unselectedColor = HydraColors.Secondary),
                        )
                        Text(label, style = MaterialTheme.typography.bodyLarge, color = HydraColors.Muted, modifier = Modifier.padding(start = 12.dp))
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.settings_cancel), color = HydraColors.Muted) }
        },
    )
}
