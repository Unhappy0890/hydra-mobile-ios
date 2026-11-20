package gg.hydralauncher.mobile.core.ui

import androidx.lifecycle.Lifecycle
import androidx.navigation.NavController
import androidx.navigation.NavOptionsBuilder

val NavController.isSettled: Boolean
    get() = currentBackStackEntry?.lifecycle?.currentState?.isAtLeast(Lifecycle.State.RESUMED) != false

fun <T : Any> NavController.navigateOnce(route: T, builder: NavOptionsBuilder.() -> Unit = {}) {
    if (isSettled) navigate(route, builder)
}

fun NavController.popOnce(): Boolean = isSettled && popBackStack()

inline fun <reified T : Any> NavController.popToOnce(inclusive: Boolean): Boolean = isSettled && popBackStack<T>(inclusive)
