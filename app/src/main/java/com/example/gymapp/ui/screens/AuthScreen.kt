package com.example.gymapp.ui.screens

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.filled.Email
import androidx.compose.material.icons.filled.Key
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.PhoneAndroid
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material.icons.outlined.BackHand
import com.example.gymapp.ui.theme.Button
import com.example.gymapp.ui.theme.GymCapsuleShape
import com.example.gymapp.ui.theme.NightFill
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import com.example.gymapp.ui.components.GymModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.example.gymapp.R
import com.example.gymapp.auth.AuthUiState
import com.example.gymapp.auth.MAX_LOGIN_PASSWORD_UTF8_BYTES
import com.example.gymapp.auth.SIGN_UP_DISPLAY_NAME_CHARACTERS_ERROR
import com.example.gymapp.auth.SIGN_UP_DISPLAY_NAME_LENGTH_ERROR
import com.example.gymapp.auth.SIGN_UP_DISPLAY_NAME_MAX_CODE_POINTS
import com.example.gymapp.auth.SIGN_UP_DISPLAY_NAME_RULES_ERROR
import com.example.gymapp.auth.SavedLocalProfile
import com.example.gymapp.auth.SignUpDisplayNameCheck
import com.example.gymapp.auth.checkSignUpDisplayName
import com.example.gymapp.auth.message
import com.example.gymapp.auth.boundedNewLocalDisplayNameDraft
import com.example.gymapp.auth.NEW_PASSWORD_POLICY_ERROR
import com.example.gymapp.auth.newPasswordLengthIsValid
import com.example.gymapp.auth.validatedNewLocalDisplayNameOrNull
import com.example.gymapp.ui.components.AppPanel
import com.example.gymapp.ui.components.WordShrinkText
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import com.example.gymapp.ui.components.AppBrandMark
import com.example.gymapp.ui.components.BrandHeroPanel
import com.example.gymapp.ui.components.brandButtonColors
import com.example.gymapp.ui.components.HeroPanel
import com.example.gymapp.ui.components.HeroTone
import com.example.gymapp.ui.components.brandFillColor
import com.example.gymapp.ui.components.SectionTitle
import com.example.gymapp.ui.components.appLanguageOptions
import com.example.gymapp.util.AppLanguage
import com.example.gymapp.util.asString
import androidx.compose.material3.LocalContentColor
import com.example.gymapp.ui.theme.TintedButton

private const val MAX_AUTH_EMAIL_DRAFT_CHARS = 254
internal const val MAX_AUTH_PASSWORD_DRAFT_UTF8_BYTES = MAX_LOGIN_PASSWORD_UTF8_BYTES

internal fun boundedAuthEmailDraft(value: String): String =
    value.take(MAX_AUTH_EMAIL_DRAFT_CHARS)

internal fun boundedAuthPasswordDraft(value: String): String {
    if (value.toByteArray(Charsets.UTF_8).size <= MAX_AUTH_PASSWORD_DRAFT_UTF8_BYTES) {
        return value
    }
    val bounded = StringBuilder(minOf(value.length, MAX_AUTH_PASSWORD_DRAFT_UTF8_BYTES))
    var byteCount = 0
    var index = 0
    while (index < value.length) {
        val codePoint = value.codePointAt(index)
        val encoded = String(Character.toChars(codePoint)).toByteArray(Charsets.UTF_8)
        if (byteCount + encoded.size > MAX_AUTH_PASSWORD_DRAFT_UTF8_BYTES) break
        bounded.appendCodePoint(codePoint)
        byteCount += encoded.size
        index += Character.charCount(codePoint)
    }
    return bounded.toString()
}

class AuthDraftViewModel : ViewModel() {
    val email = mutableStateOf("")
    val password = mutableStateOf("")
    val signUpEmail = mutableStateOf("")
    val signUpEmailConfirm = mutableStateOf("")
    val signUpPassword = mutableStateOf("")
    val signUpPasswordConfirm = mutableStateOf("")
    val displayName = mutableStateOf("")
    val localDisplayName = mutableStateOf("")
    val isSignUp = mutableStateOf(false)
    val showOfflineSheet = mutableStateOf(false)

    fun clearSensitiveFields() {
        password.value = ""
        signUpPassword.value = ""
        signUpPasswordConfirm.value = ""
    }

    override fun onCleared() {
        clearSensitiveFields()
        super.onCleared()
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun AuthScreen(
    uiState: AuthUiState,
    selectedLanguage: AppLanguage,
    onLanguageSelected: (AppLanguage) -> Unit,
    onLogin: (email: String, password: String) -> Unit,
    onSignUp: (email: String, password: String, displayName: String) -> Unit,
    onResendConfirmation: (email: String) -> Unit,
    onDismissEmailConfirmation: (clearPendingRequest: Boolean) -> Unit,
    onPasswordReset: (email: String) -> Unit,
    savedLocalProfiles: List<SavedLocalProfile>,
    onContinueLocal: (displayName: String, resumeExisting: Boolean) -> Unit,
    draft: AuthDraftViewModel = viewModel(),
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val localizedLocalDefaultName = stringResource(R.string.auth_local_default_name)
    var email by draft.email
    var password by draft.password
    var signUpEmail by draft.signUpEmail
    var signUpEmailConfirm by draft.signUpEmailConfirm
    var signUpPassword by draft.signUpPassword
    var signUpPasswordConfirm by draft.signUpPasswordConfirm
    var displayName by draft.displayName
    var localDisplayName by draft.localDisplayName
    var isSignUp by draft.isSignUp
    var showOfflineSheet by draft.showOfflineSheet
    var loginPasswordVisible by remember { mutableStateOf(false) }
    var signUpPasswordVisible by remember { mutableStateOf(false) }
    var signUpPasswordConfirmVisible by remember { mutableStateOf(false) }
    var signUpPasswordFocused by remember { mutableStateOf(false) }
    var localMessage by remember { mutableStateOf<String?>(null) }
    var localProfileMessage by remember(selectedLanguage) { mutableStateOf<String?>(null) }
    val pendingConfirmationEmail = uiState.pendingConfirmationEmail

    DisposableEffect(draft) {
        onDispose(draft::clearSensitiveFields)
    }
    LaunchedEffect(pendingConfirmationEmail) {
        if (pendingConfirmationEmail != null) draft.clearSensitiveFields()
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .statusBarsPadding()
            .verticalScroll(rememberScrollState())
    ) {
        Column(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .widthIn(max = 560.dp)
                .fillMaxWidth()
                .heightIn(min = maxHeight)
                .padding(start = 16.dp, top = 20.dp, end = 16.dp, bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            BrandHeroPanel(
                modifier = Modifier.fillMaxWidth(),
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 10.dp)
            ) {
                BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
                    val onSelectLanguage: (AppLanguage) -> Unit = { language ->
                        localMessage = null
                        localProfileMessage = null
                        onLanguageSelected(language)
                    }
                    if (maxWidth >= 320.dp) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            AppBrandMark(modifier = Modifier.size(48.dp))
                            Text(
                                text = "GymApp",
                                modifier = Modifier.weight(1f).semantics { heading() },
                                style = MaterialTheme.typography.titleLarge,
                                fontWeight = FontWeight.Bold
                            )
                            AuthLanguageSelector(
                                selectedLanguage = selectedLanguage,
                                onLanguageSelected = onSelectLanguage
                            )
                        }
                    } else {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                AppBrandMark(modifier = Modifier.size(40.dp))
                                androidx.compose.foundation.layout.Spacer(Modifier.weight(1f))
                                AuthLanguageSelector(
                                    selectedLanguage = selectedLanguage,
                                    onLanguageSelected = onSelectLanguage
                                )
                            }
                            Text(
                                text = "GymApp",
                                modifier = Modifier.semantics { heading() },
                                style = MaterialTheme.typography.titleLarge,
                                fontWeight = FontWeight.Bold
                            )
                        }
                    }
                }
            }

            AppPanel(
                modifier = Modifier.fillMaxWidth(),
                highlighted = true
            ) {
                Column(
                    modifier = Modifier.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    Text(
                        text = stringResource(
                            when {
                                pendingConfirmationEmail != null -> R.string.auth_confirmation_title
                                isSignUp -> R.string.auth_create_account
                                else -> R.string.auth_welcome_back
                            }
                        ),
                        modifier = Modifier.semantics { heading() },
                        style = MaterialTheme.typography.headlineMedium
                    )

                    pendingConfirmationEmail?.let {
                        Text(
                            text = stringResource(R.string.auth_confirmation_body),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }

                    if (pendingConfirmationEmail != null) {
                        EmailConfirmationCard(
                            email = pendingConfirmationEmail,
                            isLoading = uiState.isLoading,
                            onOpenEmail = {
                                if (!openEmailInbox(context)) {
                                    localMessage = context.getString(R.string.auth_email_app_unavailable)
                                }
                            },
                            onResend = {
                                localMessage = null
                                onResendConfirmation(pendingConfirmationEmail)
                            },
                            onChangeAddress = {
                                signUpEmail = pendingConfirmationEmail
                                signUpEmailConfirm = ""
                                signUpPassword = ""
                                signUpPasswordConfirm = ""
                                localMessage = null
                                isSignUp = true
                                onDismissEmailConfirmation(true)
                            },
                            onBackToSignIn = {
                                email = pendingConfirmationEmail
                                password = ""
                                localMessage = null
                                isSignUp = false
                                onDismissEmailConfirmation(false)
                            }
                        )

                        localMessage?.let { message ->
                            AuthStatusBanner(message = message, isError = true)
                        }
                        uiState.message?.let { message ->
                            AuthStatusBanner(
                                message = message.asString(),
                                isError = uiState.messageIsError
                            )
                        }
                    } else {
                    AuthModeSelector(
                        isSignUp = isSignUp,
                        enabled = !uiState.isLoading,
                        onModeSelected = { signUpSelected ->
                            if (isSignUp != signUpSelected) {
                                localMessage = null
                                if (signUpSelected) {
                                    password = ""
                                } else {
                                    signUpPassword = ""
                                    signUpPasswordConfirm = ""
                                }
                                isSignUp = signUpSelected
                            }
                        }
                    )

                    Column(verticalArrangement = Arrangement.spacedBy(13.dp)) {
                        AuthLabeledField(label = stringResource(R.string.auth_email)) { fieldModifier ->
                            OutlinedTextField(
                                value = if (isSignUp) signUpEmail else email,
                                onValueChange = {
                                    localMessage = null
                                    if (isSignUp) {
                                        signUpEmail = boundedAuthEmailDraft(it)
                                    } else {
                                        email = boundedAuthEmailDraft(it)
                                    }
                                },
                                modifier = fieldModifier,
                                placeholder = { AuthFieldPlaceholder(AUTH_EMAIL_PLACEHOLDER) },
                                singleLine = true,
                                shape = AuthFieldShape,
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email)
                            )
                        }
                        if (isSignUp) {
                            AuthLabeledField(
                                label = stringResource(R.string.auth_repeat_email)
                            ) { fieldModifier ->
                                OutlinedTextField(
                                    value = signUpEmailConfirm,
                                    onValueChange = {
                                        localMessage = null
                                        signUpEmailConfirm = boundedAuthEmailDraft(it)
                                    },
                                    modifier = fieldModifier,
                                    placeholder = { AuthFieldPlaceholder(AUTH_EMAIL_PLACEHOLDER) },
                                    singleLine = true,
                                    shape = AuthFieldShape,
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email)
                                )
                            }
                            AuthLabeledField(
                                label = stringResource(R.string.auth_display_name)
                            ) { fieldModifier ->
                                OutlinedTextField(
                                    value = displayName,
                                    onValueChange = { value ->
                                        localMessage = null
                                        displayName = sanitizeSignUpDisplayNameDraft(value)
                                    },
                                    modifier = fieldModifier,
                                    placeholder = {
                                        AuthFieldPlaceholder(AUTH_DISPLAY_NAME_PLACEHOLDER)
                                    },
                                    singleLine = true,
                                    shape = AuthFieldShape
                                )
                            }
                        }

                        PasswordTextField(
                            value = if (isSignUp) signUpPassword else password,
                            onValueChange = {
                                localMessage = null
                                if (isSignUp) signUpPassword = it else password = it
                            },
                            passwordVisible = if (isSignUp) {
                                signUpPasswordVisible
                            } else {
                                loginPasswordVisible
                            },
                            onPasswordVisibilityChange = {
                                if (isSignUp) {
                                    signUpPasswordVisible = it
                                } else {
                                    loginPasswordVisible = it
                                }
                            },
                            modifier = Modifier.fillMaxWidth(),
                            label = stringResource(R.string.auth_password),
                            onFocusChanged = { focused ->
                                if (isSignUp) signUpPasswordFocused = focused
                            }
                        )

                        if (isSignUp) {
                            PasswordTextField(
                                value = signUpPasswordConfirm,
                                onValueChange = {
                                    localMessage = null
                                    signUpPasswordConfirm = it
                                },
                                passwordVisible = signUpPasswordConfirmVisible,
                                onPasswordVisibilityChange = { signUpPasswordConfirmVisible = it },
                                modifier = Modifier.fillMaxWidth(),
                                label = stringResource(R.string.auth_repeat_password)
                            )
                        }
                    }

                    if (isSignUp && signUpPasswordFocused) {
                        Text(
                            text = stringResource(R.string.auth_signup_requirements),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }

                    localMessage?.let { message ->
                        AuthStatusBanner(message = message, isError = true)
                    }
                    uiState.message?.let { message ->
                        AuthStatusBanner(
                            message = message.asString(),
                            isError = uiState.messageIsError
                        )
                    }

                    Button(
                        onClick = {
                            if (isSignUp) {
                                val validation = validateSignUpInput(
                                    email = signUpEmail,
                                    emailConfirm = signUpEmailConfirm,
                                    password = signUpPassword,
                                    passwordConfirm = signUpPasswordConfirm,
                                    displayName = displayName
                                )
                                if (validation == null) {
                                    onSignUp(signUpEmail, signUpPassword, displayName)
                                } else {
                                    localMessage = localizedAuthValidationMessage(context, validation)
                                }
                            } else {
                                val validation = validateLoginInput(
                                    email = email,
                                    password = password
                                )
                                if (validation == null) {
                                    onLogin(email, password)
                                } else {
                                    localMessage = localizedAuthValidationMessage(context, validation)
                                }
                            }
                        },
                        enabled = !uiState.isLoading,
                        shape = GymCapsuleShape,
                        colors = brandButtonColors(),
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 50.dp)
                    ) {
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(9.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            if (uiState.isLoading) {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(18.dp),
                                    color = Color.White,
                                    strokeWidth = 2.dp
                                )
                            }
                            Text(
                                stringResource(
                                    if (isSignUp) {
                                        R.string.auth_create_account
                                    } else {
                                        R.string.auth_log_in
                                    }
                                )
                            )
                        }
                    }

                    if (!isSignUp) {
                        TextButton(
                            onClick = {
                                val validation = validateRecoveryEmailInput(email)
                                if (validation == null) {
                                    localMessage = null
                                    onPasswordReset(email)
                                } else {
                                    localMessage = localizedAuthValidationMessage(context, validation)
                                }
                            },
                            enabled = !uiState.isLoading,
                            shape = GymCapsuleShape,
                            colors = ButtonDefaults.textButtonColors(
                                contentColor = MaterialTheme.colorScheme.primary
                            ),
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 48.dp)
                        ) {
                            Text(
                                text = stringResource(R.string.auth_forgot_password),
                                style = MaterialTheme.typography.bodyMedium,
                                fontWeight = FontWeight.Medium
                            )
                        }
                    }

                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    TextButton(
                        onClick = {
                            localProfileMessage = null
                            draft.clearSensitiveFields()
                            showOfflineSheet = true
                        },
                        enabled = !uiState.isLoading,
                        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                        shape = GymCapsuleShape,
                        colors = ButtonDefaults.textButtonColors(
                            contentColor = MaterialTheme.colorScheme.primary
                        )
                    ) {
                        Icon(
                            Icons.Default.PhoneAndroid,
                            contentDescription = null,
                            modifier = Modifier.size(18.dp)
                        )
                        Text(
                            text = stringResource(R.string.auth_continue_offline),
                            modifier = Modifier.padding(start = 8.dp),
                            style = MaterialTheme.typography.bodyMedium,
                            fontWeight = FontWeight.Medium
                        )
                    }
                    }
                }
            }

            AppPanel(modifier = Modifier.fillMaxWidth()) {
                Column(
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(
                        text = stringResource(R.string.auth_legal_consequence),
                        modifier = Modifier.fillMaxWidth(),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center
                    )
                    // One row (28dp apart) when both links fit, otherwise a stacked list with no gap
                    // (iOS `ViewThatFits`): a label never wraps mid-text.
                    FlowRow(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(
                            28.dp,
                            Alignment.CenterHorizontally
                        ),
                        verticalArrangement = Arrangement.spacedBy(0.dp)
                    ) {
                        AuthExternalLink(
                            label = stringResource(R.string.auth_privacy_policy),
                            url = AUTH_PRIVACY_URL,
                            icon = Icons.Outlined.BackHand
                        )
                        AuthExternalLink(
                            label = stringResource(R.string.auth_support),
                            url = AUTH_SUPPORT_URL,
                            icon = Icons.AutoMirrored.Outlined.HelpOutline
                        )
                    }
                }
            }
        }

    }

    if (showOfflineSheet) {
        GymModalBottomSheet(onDismissRequest = { showOfflineSheet = false }) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(start = 18.dp, end = 18.dp, bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Text(
                    text = stringResource(R.string.auth_offline_profile),
                    modifier = Modifier.semantics { heading() },
                    style = MaterialTheme.typography.headlineSmall
                )
                Text(
                    text = stringResource(R.string.auth_offline_consequence),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                uiState.message?.takeIf { uiState.messageIsError }?.let { message ->
                    AuthStatusBanner(message = message.asString(), isError = true)
                }
                AuthLabeledField(
                    label = stringResource(R.string.auth_local_profile_name)
                ) { fieldModifier ->
                    OutlinedTextField(
                        value = localDisplayName,
                        onValueChange = {
                            localProfileMessage = null
                            localDisplayName = boundedNewLocalDisplayNameDraft(it)
                        },
                        modifier = fieldModifier,
                        placeholder = {
                            AuthFieldPlaceholder(stringResource(R.string.auth_local_default_name))
                        },
                        singleLine = true,
                        shape = AuthFieldShape
                    )
                }
                localProfileMessage?.let { message ->
                    AuthStatusBanner(message = message, isError = true)
                }
                Button(
                    onClick = {
                        val validation = validateLocalAccountInput(localDisplayName)
                        if (validation == null) {
                            localProfileMessage = null
                            onContinueLocal(
                                localDisplayName.trim().ifBlank { localizedLocalDefaultName },
                                false
                            )
                        } else {
                            localProfileMessage = localizedAuthValidationMessage(context, validation)
                        }
                    },
                    enabled = !uiState.isLoading,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp),
                    shape = GymCapsuleShape,
                    colors = brandButtonColors()
                ) {
                    Text(stringResource(R.string.auth_continue_offline))
                }
                TextButton(
                    onClick = { showOfflineSheet = false },
                    modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                    shape = GymCapsuleShape,
                    colors = ButtonDefaults.textButtonColors(
                        contentColor = MaterialTheme.colorScheme.primary
                    )
                ) {
                    Text(
                        text = stringResource(R.string.action_cancel),
                        style = MaterialTheme.typography.bodyMedium
                    )
                }
                if (savedLocalProfiles.isNotEmpty()) {
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    Text(
                        text = stringResource(R.string.auth_saved_profiles),
                        modifier = Modifier.semantics { heading() },
                        style = MaterialTheme.typography.titleMedium
                    )
                    savedLocalProfiles.forEach { savedProfile ->
                        TintedButton(
                            onClick = { onContinueLocal(savedProfile.id, true) },
                            enabled = !uiState.isLoading,
                            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                            shape = GymCapsuleShape
                        ) {
                            Text(
                                savedProfile.displayName,
                                maxLines = 1,
                                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AuthLanguageSelector(
    selectedLanguage: AppLanguage,
    onLanguageSelected: (AppLanguage) -> Unit,
    modifier: Modifier = Modifier
) {
    var expanded by remember { mutableStateOf(false) }
    Box(modifier = modifier) {
        // Capsule on the brand hero: tonal tile fill, globe + language code, at least 44dp tall.
        Row(
            modifier = Modifier
                .heightIn(min = 44.dp)
                .clip(CircleShape)
                .background(HeroTone.tile)
                .clickable(role = Role.Button) { expanded = true }
                .padding(horizontal = 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(
                Icons.Default.Language,
                contentDescription = stringResource(R.string.cd_language),
                modifier = Modifier.size(18.dp),
                tint = HeroTone.actionLabel
            )
            Text(
                text = selectedLanguage.visibleCode(),
                modifier = Modifier.padding(start = 6.dp),
                style = MaterialTheme.typography.labelLarge,
                color = HeroTone.actionLabel
            )
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            appLanguageOptions().forEach { (language, label) ->
                DropdownMenuItem(
                    text = {
                        Text(
                            text = label,
                            color = if (language == selectedLanguage) {
                                MaterialTheme.colorScheme.primary
                            } else {
                                MaterialTheme.colorScheme.onSurface
                            }
                        )
                    },
                    onClick = {
                        expanded = false
                        onLanguageSelected(language)
                    }
                )
            }
        }
    }
}

internal fun AppLanguage.visibleCode(): String = when (this) {
    AppLanguage.EN -> "EN"
    AppLanguage.UK -> "UK"
    AppLanguage.RU -> "RU"
}

@Composable
private fun AuthExternalLink(
    label: String,
    url: String,
    icon: ImageVector,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    TextButton(
        onClick = { openStaticWebPage(context, url) },
        modifier = modifier.heightIn(min = 48.dp),
        contentPadding = PaddingValues(horizontal = 2.dp),
        colors = ButtonDefaults.textButtonColors(
            contentColor = MaterialTheme.colorScheme.onSurface
        )
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            modifier = Modifier.size(15.dp)
        )
        Text(
            text = label,
            modifier = Modifier.padding(start = 2.dp),
            maxLines = 1,
            softWrap = false,
            textAlign = TextAlign.Center,
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal)
        )
    }
}

private fun openStaticWebPage(context: Context, url: String) {
    runCatching {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
    }
}

private const val AUTH_PRIVACY_URL = "https://gymapptracker.com/privacy-policy.html"
private const val AUTH_SUPPORT_URL = "https://gymapptracker.com/support.html"

private fun openEmailInbox(context: Context): Boolean {
    return try {
        context.startActivity(
            Intent(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_APP_EMAIL)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        )
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }
}

@Composable
private fun EmailConfirmationCard(
    email: String,
    isLoading: Boolean,
    onOpenEmail: () -> Unit,
    onResend: () -> Unit,
    onChangeAddress: () -> Unit,
    onBackToSignIn: () -> Unit,
    modifier: Modifier = Modifier
) {
    val accent = MaterialTheme.colorScheme.primary
    val shape = RoundedCornerShape(20.dp)
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .background(HeroTone.surface)
            .semantics { liveRegion = LiveRegionMode.Polite }
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .size(44.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(accent.copy(alpha = 0.14f)),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = Icons.Filled.Email,
                    contentDescription = null,
                    tint = accent
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(
                    text = stringResource(R.string.auth_confirmation_sent_to),
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                Text(
                    text = email,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    color = MaterialTheme.colorScheme.onSurface
                )
            }
        }

        Text(
            text = stringResource(R.string.auth_confirmation_spam_hint),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )

        Button(
            onClick = onOpenEmail,
            enabled = !isLoading,
            shape = GymCapsuleShape,
            modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp)
        ) {
            Text(stringResource(R.string.auth_confirmation_open_email))
        }
        TintedButton(
            onClick = onResend,
            enabled = !isLoading,
            shape = GymCapsuleShape,
            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)
        ) {
            Text(stringResource(R.string.auth_confirmation_resend))
        }
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            TextButton(
                onClick = onChangeAddress,
                enabled = !isLoading,
                modifier = Modifier.fillMaxWidth()
            ) {
                Text(stringResource(R.string.auth_confirmation_change_address))
            }
            TextButton(
                onClick = onBackToSignIn,
                enabled = !isLoading,
                modifier = Modifier.fillMaxWidth()
            ) {
                Text(stringResource(R.string.auth_confirmation_back_to_sign_in))
            }
        }
    }
}

@Composable
fun PasswordUpdateScreen(
    uiState: AuthUiState,
    onUpdatePassword: (password: String) -> Unit,
    onCancel: () -> Unit,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    var password by remember { mutableStateOf("") }
    var passwordConfirm by remember { mutableStateOf("") }
    var passwordVisible by remember { mutableStateOf(false) }
    var passwordConfirmVisible by remember { mutableStateOf(false) }
    var passwordFocused by remember { mutableStateOf(false) }
    var localMessage by remember { mutableStateOf<String?>(null) }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
    ) {
        Column(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .widthIn(max = 560.dp)
                .fillMaxWidth()
                .heightIn(min = maxHeight)
                .padding(start = 16.dp, top = 20.dp, end = 16.dp, bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            HeroPanel(modifier = Modifier.fillMaxWidth()) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    AuthHeroMark(imageVector = Icons.Filled.Key)
                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        Text(
                            text = stringResource(R.string.auth_choose_new_password),
                            modifier = Modifier.semantics { heading() },
                            style = MaterialTheme.typography.titleLarge
                        )
                        Text(
                            text = stringResource(R.string.auth_recovery_verified),
                            style = MaterialTheme.typography.bodyMedium,
                            color = HeroTone.supporting
                        )
                    }
                }
            }

            AppPanel(
                modifier = Modifier.fillMaxWidth(),
                highlighted = true
            ) {
                Column(
                    modifier = Modifier.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(13.dp)) {
                        PasswordTextField(
                            value = password,
                            onValueChange = {
                                localMessage = null
                                password = it
                            },
                            passwordVisible = passwordVisible,
                            onPasswordVisibilityChange = { passwordVisible = it },
                            modifier = Modifier.fillMaxWidth(),
                            label = stringResource(R.string.auth_new_password),
                            onFocusChanged = { passwordFocused = it }
                        )
                        PasswordTextField(
                            value = passwordConfirm,
                            onValueChange = {
                                localMessage = null
                                passwordConfirm = it
                            },
                            passwordVisible = passwordConfirmVisible,
                            onPasswordVisibilityChange = { passwordConfirmVisible = it },
                            modifier = Modifier.fillMaxWidth(),
                            label = stringResource(R.string.auth_repeat_password)
                        )
                    }
                    if (passwordFocused) {
                        Text(
                            text = stringResource(R.string.auth_new_password_requirements),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    localMessage?.let { message ->
                        AuthStatusBanner(message = message, isError = true)
                    }
                    uiState.message?.let { message ->
                        AuthStatusBanner(
                            message = message.asString(),
                            isError = uiState.messageIsError
                        )
                    }
                    Button(
                        onClick = {
                            val validation = validatePasswordUpdateInput(password, passwordConfirm)
                            if (validation == null) {
                                localMessage = null
                                onUpdatePassword(password)
                            } else {
                                localMessage = localizedAuthValidationMessage(context, validation)
                            }
                        },
                        enabled = !uiState.isLoading,
                        shape = GymCapsuleShape,
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 50.dp)
                    ) {
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(9.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            if (uiState.isLoading) {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(18.dp),
                                    color = LocalContentColor.current,
                                    strokeWidth = 2.dp
                                )
                            }
                            Text(
                                stringResource(
                                    if (uiState.isLoading) {
                                        R.string.auth_updating_password
                                    } else {
                                        R.string.auth_update_password
                                    }
                                )
                            )
                        }
                    }
                    TextButton(
                        onClick = onCancel,
                        enabled = !uiState.isLoading,
                        shape = GymCapsuleShape,
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                    ) {
                        Text(stringResource(R.string.auth_cancel_recovery))
                    }
                }
            }
        }
    }
}

@Composable
private fun AuthHeroMark(
    imageVector: ImageVector,
    modifier: Modifier = Modifier
) {
    val shape = RoundedCornerShape(22.dp)

    // Flat brand-blue badge: a solid fill with a white glyph, no gradient or shadow.
    Box(
        modifier = modifier
            .size(72.dp)
            .clip(shape)
            .background(brandFillColor(), shape),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = imageVector,
            contentDescription = null,
            modifier = Modifier.size(30.dp),
            tint = Color.White
        )
    }
}

@Composable
private fun AuthModeSelector(
    isSignUp: Boolean,
    enabled: Boolean,
    onModeSelected: (isSignUp: Boolean) -> Unit,
    modifier: Modifier = Modifier
) {
    // Same look as the shared `GymSegmentedControl` (iOS segmented control): one grey track with a
    // neutral raised pill under the selected option. Kept local because the mode switch is disabled
    // while a request is running and `GymSegmentedControl` has no `enabled` state.
    val shape = RoundedCornerShape(10.dp)
    val stacked = LocalDensity.current.fontScale >= 1.8f
    val containerModifier = modifier
        .fillMaxWidth()
        .alpha(if (enabled) 1f else 0.56f)
        .clip(shape)
        .background(MaterialTheme.colorScheme.surfaceVariant)
        .selectableGroup()
    val logInText = stringResource(R.string.auth_log_in)
    val signUpText = stringResource(R.string.auth_sign_up)
    if (stacked) {
        // Accessibility text sizes: one option per line so no label has to break mid-word.
        Column(modifier = containerModifier) {
            AuthModeOption(
                text = logInText,
                selected = !isSignUp,
                enabled = enabled,
                onClick = { onModeSelected(false) },
                modifier = Modifier.fillMaxWidth()
            )
            AuthModeOption(
                text = signUpText,
                selected = isSignUp,
                enabled = enabled,
                onClick = { onModeSelected(true) },
                modifier = Modifier.fillMaxWidth()
            )
        }
    } else {
        Row(modifier = containerModifier) {
            AuthModeOption(
                text = logInText,
                selected = !isSignUp,
                enabled = enabled,
                onClick = { onModeSelected(false) },
                modifier = Modifier.weight(1f)
            )
            AuthModeOption(
                text = signUpText,
                selected = isSignUp,
                enabled = enabled,
                onClick = { onModeSelected(true) },
                modifier = Modifier.weight(1f)
            )
        }
    }
}

@Composable
private fun AuthModeOption(
    text: String,
    selected: Boolean,
    enabled: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val shape = RoundedCornerShape(8.dp)
    // Selected = neutral pill (white, or the dark fill tone) with label-colour text; accent blue is
    // never a segment fill.
    val backgroundColor = when {
        !selected -> Color.Transparent
        isSystemInDarkTheme() -> NightFill
        else -> Color.White
    }
    // The touch target is the full 48dp cell; the visible pill is inset 2dp inside the track.
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .selectable(
                selected = selected,
                enabled = enabled,
                role = Role.RadioButton,
                onClick = onClick
            )
            .heightIn(min = 48.dp)
            .padding(2.dp)
            .clip(shape)
            .background(backgroundColor)
            .padding(horizontal = 10.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center
    ) {
        WordShrinkText(
            text = text,
            color = if (selected) {
                MaterialTheme.colorScheme.onSurface
            } else {
                MaterialTheme.colorScheme.onSurfaceVariant
            },
            style = MaterialTheme.typography.labelLarge,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            textAlign = TextAlign.Center
        )
    }
}

@Composable
private fun AuthStatusBanner(
    message: String,
    isError: Boolean,
    modifier: Modifier = Modifier
) {
    val accent = if (isError) {
        MaterialTheme.colorScheme.error
    } else {
        MaterialTheme.colorScheme.primary
    }
    val shape = RoundedCornerShape(16.dp)
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .background(accent.copy(alpha = 0.11f))
            .semantics(mergeDescendants = true) {
                liveRegion = LiveRegionMode.Polite
            }
            .padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.Top
    ) {
        Icon(
            imageVector = if (isError) Icons.Filled.Error else Icons.Filled.CheckCircle,
            contentDescription = null,
            modifier = Modifier.size(20.dp),
            tint = accent
        )
        Text(
            text = message,
            modifier = Modifier.weight(1f),
            color = MaterialTheme.colorScheme.onSurface,
            style = MaterialTheme.typography.bodyMedium
        )
    }
}

@Composable
private fun PasswordTextField(
    value: String,
    onValueChange: (String) -> Unit,
    passwordVisible: Boolean,
    onPasswordVisibilityChange: (Boolean) -> Unit,
    label: String,
    onFocusChanged: (Boolean) -> Unit = {},
    modifier: Modifier = Modifier
) {
    // Like iOS, the placeholder repeats the field name under the label.
    AuthLabeledField(label = label, modifier = modifier) { fieldModifier ->
        OutlinedTextField(
            value = value,
            onValueChange = { onValueChange(boundedAuthPasswordDraft(it)) },
            modifier = fieldModifier.onFocusChanged { state -> onFocusChanged(state.isFocused) },
            placeholder = { AuthFieldPlaceholder(label) },
            singleLine = true,
            shape = AuthFieldShape,
            visualTransformation = if (passwordVisible) {
                VisualTransformation.None
            } else {
                PasswordVisualTransformation()
            },
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
            trailingIcon = {
                IconButton(onClick = { onPasswordVisibilityChange(!passwordVisible) }) {
                    Icon(
                        imageVector = if (passwordVisible) Icons.Filled.VisibilityOff else Icons.Filled.Visibility,
                        contentDescription = stringResource(
                            if (passwordVisible) R.string.auth_hide_password else R.string.auth_show_password
                        )
                    )
                }
            }
        )
    }
}

private val AuthFieldShape = RoundedCornerShape(16.dp)

// Not translated: the same sample values iOS shows in these fields.
private const val AUTH_EMAIL_PLACEHOLDER = "you@example.com"
private const val AUTH_DISPLAY_NAME_PLACEHOLDER = "Athlete"

/**
 * iOS-style form field: the name sits above the input as a label and the input itself only shows a
 * placeholder. The visible label is hidden from accessibility because [field] receives a modifier that
 * names the input with the same text, so TalkBack reads the name once, on the input.
 */
@Composable
private fun AuthLabeledField(
    label: String,
    modifier: Modifier = Modifier,
    field: @Composable (Modifier) -> Unit
) {
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(
            text = label,
            modifier = Modifier.clearAndSetSemantics { },
            style = MaterialTheme.typography.labelLarge,
            fontWeight = FontWeight.SemiBold,
            color = MaterialTheme.colorScheme.onSurface
        )
        field(
            Modifier
                .fillMaxWidth()
                .semantics { contentDescription = label }
        )
    }
}

@Composable
private fun AuthFieldPlaceholder(text: String) {
    Text(text = text, maxLines = 1, overflow = TextOverflow.Ellipsis)
}

private fun localizedAuthValidationMessage(context: Context, message: String): String {
    val resource = when (message) {
        "Enter your email." -> R.string.auth_error_email_required
        "Enter a valid email address." -> R.string.auth_error_email_invalid
        "Enter your password." -> R.string.auth_error_password_required
        "Password is too long." -> R.string.auth_error_password_too_long
        "Repeat your email." -> R.string.auth_error_repeat_email
        "Email does not match." -> R.string.auth_error_email_mismatch
        SIGN_UP_DISPLAY_NAME_LENGTH_ERROR -> R.string.auth_error_display_name_length
        SIGN_UP_DISPLAY_NAME_CHARACTERS_ERROR -> R.string.auth_error_display_name_characters
        SIGN_UP_DISPLAY_NAME_RULES_ERROR -> R.string.auth_error_display_name_rules
        NEW_PASSWORD_POLICY_ERROR -> R.string.auth_error_password_minimum
        "Passwords do not match." -> R.string.auth_error_password_mismatch
        "Enter a new password." -> R.string.auth_error_new_password_required
        "Local profile name is invalid or too long." -> R.string.auth_error_local_profile_name
        "Display name must be 2–32 characters and use letters, numbers, spaces, dot, dash or underscore." ->
            R.string.auth_error_local_profile_contract
        else -> return message
    }
    return context.getString(resource)
}

internal fun validateLoginInput(
    email: String,
    password: String
): String? {
    val cleanEmail = normalizeAuthEmail(email)
    return when {
        cleanEmail.isBlank() -> "Enter your email."
        !isValidEmail(cleanEmail) -> "Enter a valid email address."
        password.isBlank() -> "Enter your password."
        password.toByteArray(Charsets.UTF_8).size > MAX_AUTH_PASSWORD_DRAFT_UTF8_BYTES ->
            "Password is too long."
        else -> null
    }
}

/**
 * Shared sign-up display-name draft rule (mirrored by iOS `AuthDisplayNameRule`):
 * keep letters, digits, space, dot, dash and underscore, collapse whitespace runs
 * to one space, and clamp to 32 Unicode code points without splitting a pair.
 */
internal fun sanitizeSignUpDisplayNameDraft(value: String): String {
    val result = StringBuilder(minOf(value.length, SIGN_UP_DISPLAY_NAME_MAX_CODE_POINTS))
    var codePoints = 0
    var index = 0
    var previousWasSpace = false
    while (index < value.length && codePoints < SIGN_UP_DISPLAY_NAME_MAX_CODE_POINTS) {
        val codePoint = value.codePointAt(index)
        index += Character.charCount(codePoint)
        val isSpace = Character.isWhitespace(codePoint) || Character.isSpaceChar(codePoint)
        val allowed = isSpace || Character.isLetterOrDigit(codePoint) ||
            codePoint == '.'.code || codePoint == '-'.code || codePoint == '_'.code
        if (!allowed) continue
        if (isSpace) {
            if (previousWasSpace) continue
            result.append(' ')
            previousWasSpace = true
        } else {
            result.appendCodePoint(codePoint)
            previousWasSpace = false
        }
        codePoints += 1
    }
    return result.toString()
}

internal fun validateSignUpInput(
    email: String,
    emailConfirm: String,
    password: String,
    passwordConfirm: String,
    displayName: String
): String? {
    val cleanEmail = normalizeAuthEmail(email)
    val cleanEmailConfirm = normalizeAuthEmail(emailConfirm)
    val nameRejection = (checkSignUpDisplayName(displayName) as? SignUpDisplayNameCheck.Rejected)?.reason
    return when {
        cleanEmail.isBlank() -> "Enter your email."
        !isValidEmail(cleanEmail) -> "Enter a valid email address."
        cleanEmailConfirm.isBlank() -> "Repeat your email."
        cleanEmail != cleanEmailConfirm -> "Email does not match."
        nameRejection != null -> nameRejection.message()
        !newPasswordLengthIsValid(password) -> NEW_PASSWORD_POLICY_ERROR
        password != passwordConfirm -> "Passwords do not match."
        else -> null
    }
}

internal fun validateConfirmationEmailInput(email: String): String? {
    val cleanEmail = normalizeAuthEmail(email)
    return when {
        cleanEmail.isBlank() -> "Enter your email."
        !isValidEmail(cleanEmail) -> "Enter a valid email address."
        else -> null
    }
}

internal fun validateRecoveryEmailInput(email: String): String? {
    return validateConfirmationEmailInput(email)
}

internal fun validateLocalAccountInput(displayName: String): String? {
    val candidate = displayName.trim()
    if (candidate.isBlank()) return null
    return if (validatedNewLocalDisplayNameOrNull(candidate) == null) {
        "Display name must be 2–32 characters and use letters, numbers, spaces, dot, dash or underscore."
    } else {
        null
    }
}

internal fun validatePasswordUpdateInput(
    password: String,
    passwordConfirm: String
): String? {
    return when {
        password.isBlank() -> "Enter a new password."
        !newPasswordLengthIsValid(password) -> NEW_PASSWORD_POLICY_ERROR
        password != passwordConfirm -> "Passwords do not match."
        else -> null
    }
}

private fun normalizeAuthEmail(email: String): String {
    return email.trim().lowercase()
}

private fun isValidEmail(email: String): Boolean {
    return Regex("^[^\\s@]+@[^\\s@]+\\.[^\\s@]{2,}$").matches(email) && email.length <= 254
}
