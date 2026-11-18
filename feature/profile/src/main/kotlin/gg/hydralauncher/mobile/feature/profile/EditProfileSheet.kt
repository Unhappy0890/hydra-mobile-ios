package gg.hydralauncher.mobile.feature.profile

import android.graphics.Bitmap
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import gg.hydralauncher.mobile.core.designsystem.component.HydraBottomSheet
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.component.HydraButtonStyle
import gg.hydralauncher.mobile.core.designsystem.component.HydraDivider
import gg.hydralauncher.mobile.core.designsystem.component.SheetActionItem
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.ProfileEditResult
import gg.hydralauncher.mobile.core.model.ProfileImageLimits
import gg.hydralauncher.mobile.core.model.ProfileTextLimits
import java.io.ByteArrayOutputStream
import java.io.InputStream
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val DisplayNameLength = 3..50
private const val CROP_SOURCE_BYTES = 40 * 1024 * 1024
private const val GIF_MIME = "image/gif"

private class PendingCrop(val target: ProfileImageTarget, val bitmap: Bitmap)

private fun InputStream.readAtMost(limit: Int): ByteArray {
    val out = ByteArrayOutputStream()
    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
    while (out.size() <= limit) {
        val count = read(buffer)
        if (count < 0) break
        out.write(buffer, 0, count)
    }
    return out.toByteArray()
}

enum class ProfileImageTarget { Avatar, Banner }

private val ProfileImageTarget.byteLimit: Int
    get() = when (this) {
        ProfileImageTarget.Avatar -> ProfileImageLimits.AVATAR_BYTES
        ProfileImageTarget.Banner -> ProfileImageLimits.BANNER_BYTES
    }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun EditProfileSheet(
    displayName: String,
    bio: String,
    hasBanner: Boolean,
    isCloudSubscriber: Boolean,
    saving: Boolean,
    onSave: (displayName: String?, bio: String?) -> Unit,
    onPickImage: (ProfileImageTarget, bytes: ByteArray, mimeType: String) -> Unit,
    onPickFailed: (ProfileEditResult) -> Unit,
    onRemoveBanner: () -> Unit,
    onDismiss: () -> Unit,
) {
    var name by rememberSaveable { mutableStateOf(displayName) }
    var about by rememberSaveable { mutableStateOf(bio.trim()) }
    var target by rememberSaveable { mutableStateOf(ProfileImageTarget.Avatar) }
    var pendingCrop by remember { mutableStateOf<PendingCrop?>(null) }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val picker = rememberLauncherForActivityResult(PickVisualMedia()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        val picked = target
        scope.launch {
            val resolver = context.contentResolver
            val limit = picked.byteLimit
            val mimeType = resolver.getType(uri)
            val readLimit = if (mimeType == GIF_MIME) limit else CROP_SOURCE_BYTES
            val read = try {
                withContext(Dispatchers.IO) { resolver.openInputStream(uri)?.use { it.readAtMost(readLimit) } }
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                null
            }
            when {
                read == null || mimeType == null -> onPickFailed(ProfileEditResult.Unreadable)
                read.size > readLimit -> onPickFailed(ProfileEditResult.TooLarge)
                mimeType == GIF_MIME -> onPickImage(picked, read, mimeType)
                else -> decodeForCrop(read)?.let { pendingCrop = PendingCrop(picked, it) }
                    ?: onPickFailed(ProfileEditResult.Unreadable)
            }
        }
    }
    val trimmed = name.trim()
    val nameValid = trimmed.length in DisplayNameLength
    val nameChange = trimmed.takeIf { it != displayName }
    val bioChange = about.trim().takeIf { it != bio.trim() }
    val fieldColors = OutlinedTextFieldDefaults.colors(
        focusedBorderColor = HydraColors.Muted,
        unfocusedBorderColor = HydraColors.Border,
        focusedContainerColor = HydraColors.Background,
        unfocusedContainerColor = HydraColors.Background,
        cursorColor = HydraColors.Muted,
        focusedTextColor = HydraColors.Muted,
        unfocusedTextColor = HydraColors.Muted,
        focusedLabelColor = HydraColors.Muted,
        unfocusedLabelColor = HydraColors.Secondary,
    )
    HydraBottomSheet(onDismissRequest = onDismiss) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                stringResource(R.string.profile_edit),
                style = MaterialTheme.typography.titleLarge.copy(fontSize = 20.sp),
                modifier = Modifier.weight(1f),
            )
            if (saving) CircularProgressIndicator(color = HydraColors.Muted, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
        }
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(
                value = name,
                onValueChange = { name = it.take(DisplayNameLength.last) },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
                label = { Text(stringResource(R.string.profile_display_name)) },
                isError = name.isNotEmpty() && !nameValid,
                supportingText = {
                    Text(
                        if (name.isNotEmpty() && !nameValid) {
                            stringResource(R.string.profile_display_name_length, DisplayNameLength.first, DisplayNameLength.last)
                        } else {
                            "${name.length}/${DisplayNameLength.last}"
                        },
                        color = HydraColors.Secondary,
                    )
                },
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Next),
                textStyle = MaterialTheme.typography.bodyLarge,
                shape = RoundedCornerShape(8.dp),
                colors = fieldColors,
            )
            OutlinedTextField(
                value = about,
                onValueChange = { about = it.take(ProfileTextLimits.BIO_LENGTH) },
                modifier = Modifier.fillMaxWidth(),
                minLines = 3,
                maxLines = 6,
                label = { Text(stringResource(R.string.profile_bio)) },
                placeholder = { Text(stringResource(R.string.profile_bio_placeholder), color = HydraColors.Secondary) },
                supportingText = { Text("${about.length}/${ProfileTextLimits.BIO_LENGTH}", color = HydraColors.Secondary) },
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                textStyle = MaterialTheme.typography.bodyLarge,
                shape = RoundedCornerShape(8.dp),
                colors = fieldColors,
            )
            HydraButton(
                text = stringResource(R.string.profile_save_details),
                onClick = { onSave(nameChange, bioChange) },
                enabled = nameValid && (nameChange != null || bioChange != null) && !saving,
                modifier = Modifier.fillMaxWidth(),
            )
        }
        HydraDivider(Modifier.padding(top = 16.dp, bottom = 4.dp), color = HydraColors.Border)
        SheetActionItem(
            icon = HydraIcons.User,
            label = stringResource(R.string.profile_change_avatar),
            onClick = {
                if (saving) return@SheetActionItem
                target = ProfileImageTarget.Avatar
                picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly))
            },
        )
        SheetActionItem(
            icon = HydraIcons.Image,
            label = stringResource(R.string.profile_change_banner),
            onClick = {
                if (saving) return@SheetActionItem
                target = ProfileImageTarget.Banner
                picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly))
            },
            trailing = if (isCloudSubscriber) {
                null
            } else {
                { Text(stringResource(R.string.profile_banner_cloud_only), style = MaterialTheme.typography.bodySmall, color = HydraColors.Secondary) }
            },
        )
        if (hasBanner) {
            SheetActionItem(
                icon = HydraIcons.Trash,
                label = stringResource(R.string.profile_remove_banner),
                onClick = { if (!saving) onRemoveBanner() },
                destructive = true,
            )
        }
        HydraButton(
            text = stringResource(R.string.profile_done),
            onClick = onDismiss,
            style = HydraButtonStyle.Outline,
            modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 16.dp),
        )
    }
    pendingCrop?.let { crop ->
        ImageCropDialog(
            bitmap = crop.bitmap,
            spec = if (crop.target == ProfileImageTarget.Avatar) CropSpec.Avatar else CropSpec.Banner,
            title = stringResource(if (crop.target == ProfileImageTarget.Avatar) R.string.profile_crop_avatar else R.string.profile_crop_banner),
            onApply = { image ->
                pendingCrop = null
                if (image.bytes.size > crop.target.byteLimit) {
                    onPickFailed(ProfileEditResult.TooLarge)
                } else {
                    onPickImage(crop.target, image.bytes, image.mimeType)
                }
            },
            onFailed = {
                pendingCrop = null
                onPickFailed(ProfileEditResult.Unreadable)
            },
            onDismiss = { pendingCrop = null },
        )
    }
}
