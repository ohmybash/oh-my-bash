#! bash oh-my-bash.module

# This Plugin has been deprecated and replaced by aliases/ansible, but it is kept so existing plugins=(... ansible) setups keep working.
# Remove in the next breaking release.
_omb_util_print "oh-my-bash: plugin 'ansible' is deprecated. Remove 'ansible' from plugins=(...) and add it to aliases=(... ansible)." >&2
_omb_module_require_alias ansible
