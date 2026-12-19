package gg.hydralauncher.mobile.feature.cloud

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.LifecycleStartEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CloudRepository
import gg.hydralauncher.mobile.core.data.repository.NotificationsRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors
import gg.hydralauncher.mobile.core.model.CloudGift
import gg.hydralauncher.mobile.core.model.NotificationKind
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.LocalSnackbarHostState
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.launch

@Composable
fun CloudGiftPrompt(onProfileClick: (UserSummary) -> Unit) {
    val viewModel: CloudGiftPromptViewModel = hiltViewModel()
    val gift by viewModel.gift.collectAsStateWithLifecycle()
    val snackbar = LocalSnackbarHostState.current
    val resources = LocalResources.current
    LifecycleStartEffect(viewModel) {
        viewModel.check()
        onStopOrDispose {}
    }
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            val message = when (event) {
                CloudGiftEvent.Accepted -> R.string.cloud_gift_accepted
                CloudGiftEvent.AcceptFailed -> R.string.cloud_gift_accept_failed
            }
            snackbar.showSnackbar(resources.getString(message))
        }
    }
    gift?.let { pending ->
        Dialog(
            onDismissRequest = viewModel::dismiss,
            properties = DialogProperties(usePlatformDefaultWidth = false),
        ) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 24.dp, vertical = 48.dp)
                    .clip(PromptShape)
                    .background(HydraColors.SurfaceHigh)
                    .border(1.dp, HydraColors.Border, PromptShape),
            ) {
                GiftColumn(
                    gift = pending,
                    accepting = viewModel.accepting,
                    onAccept = viewModel::accept,
                    onLater = viewModel::dismiss,
                    onProfileClick = { buyer ->
                        viewModel.dismiss()
                        onProfileClick(buyer)
                    },
                    modifier = Modifier.verticalScroll(rememberScrollState()),
                )
            }
        }
    }
}

@HiltViewModel
internal class CloudGiftPromptViewModel @Inject constructor(
    private val cloudRepository: CloudRepository,
    private val notificationsRepository: NotificationsRepository,
    private val openGifts: OpenCloudGifts,
    sessionRepository: SessionRepository,
) : ViewModel() {

    private val signedIn = sessionRepository.signedIn
    private val dismissed = mutableSetOf<String>()
    private val pending = MutableStateFlow<CloudGift?>(null)
    val gift: StateFlow<CloudGift?> = pending.asStateFlow()

    var accepting by mutableStateOf(false)
        private set

    private val eventChannel = Channel<CloudGiftEvent>(Channel.BUFFERED)
    val events: Flow<CloudGiftEvent> = eventChannel.receiveAsFlow()

    private var checking: Job? = null
    private var checkAgain = false

    init {
        viewModelScope.launch {
            signedIn.collect { signed ->
                if (signed) {
                    check()
                } else {
                    checking?.cancel()
                    pending.value = null
                    dismissed.clear()
                }
            }
        }
        viewModelScope.launch { notificationsRepository.changes.collect { check() } }
        viewModelScope.launch {
            openGifts.ids.collect { open ->
                dismissed += open
                if (pending.value?.id?.let { it in open } == true) pending.value = null
            }
        }
    }

    fun check() {
        if (!signedIn.value || pending.value != null) return
        if (checking?.isActive == true) {
            checkAgain = true
            return
        }
        checkAgain = false
        checking = viewModelScope.launch {
            val giftIds = orNull { notificationsRepository.page(skip = 0) }
                ?.notifications
                ?.mapNotNull { (it.kind as? NotificationKind.CloudGiftReceived)?.giftId }
                ?.distinct()
                ?.filterNot { it in dismissed }
                .orEmpty()
            pending.value = giftIds.firstNotNullOfOrNull { id ->
                val gift = orNull { cloudRepository.gift(id) }
                if (gift != null && !gift.pendingAcceptance) dismissed += id
                gift?.takeIf { it.pendingAcceptance && it.id !in dismissed }
            }
        }.also { job -> job.invokeOnCompletion { if (checkAgain) viewModelScope.launch { check() } } }
    }

    fun dismiss() {
        pending.value?.let { dismissed += it.id }
        pending.value = null
    }

    fun accept() {
        val gift = pending.value ?: return
        if (accepting) return
        accepting = true
        viewModelScope.launch {
            val accepted = cloudRepository.acceptGift(gift.id)
            accepting = false
            if (accepted) {
                dismissed += gift.id
                pending.value = null
            }
            eventChannel.send(if (accepted) CloudGiftEvent.Accepted else CloudGiftEvent.AcceptFailed)
        }
    }

    private suspend inline fun <T> orNull(block: () -> T): T? = try {
        block()
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (_: Exception) {
        null
    }
}

private val PromptShape = RoundedCornerShape(8.dp)
