class vs_devenv::subsystems::app_monitoring (
    Hash $config = {},
) {
    if ( $config['grafana']['enabled'] or $config['rabbitmq']['enabled'] ) {
        class { 'vs_core::app_monitoring':
            grafanaConfig   => $config['grafana'],
            kafkaConfig     => $config['kafka'],
            rabbitmqConfig  => $config['rabbitmq'],
            
            require         => Class['vs_devenv::vhosts'],
        }
    }
}