@{
    Severity     = @('Error', 'Warning')
    # WPF event handlers must accept (sender, args) even when unused; game state functions are not cmdlets.
    ExcludeRules = @('PSReviewUnusedParameter', 'PSUseShouldProcessForStateChangingFunctions', 'PSUseSingularNouns', 'PSAvoidUsingWriteHost')
}
