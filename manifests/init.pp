class vs_devenv (
    Hash $dependencies					= {},
    String $hostIp                      = '0.0.0.0',
    
    String $defaultHost,
    String $guiUrl                      = '',
    String $guiRoot                     = '',
    
    Hash $installedProjects             = {},
    Hash $mkCert                        = {},
    Boolean $useMkCert                  = false,
    
    Hash $subsystems                    = {},
    
    Array $packages                     = [],
    String $gitUserName                 = 'undefined_user_name',
    String $gitUserEmail                = 'undefined@example.com',
    Array $gitCredentials				= [],
    
    Array $apacheModules                = [],
    String $apacheVersion               = 'installed',   # Latest Version
    
    String $remiRepo                    = '',
    String $phpVersion                  = '7.2',
    Hash $phpModules                    = {},
    Hash $removePhpIniFiles             = {},
    Boolean $phpunit                    = false,
    Hash $phpSettings                   = {},
    
    String $mysqllRootPassword          = 'vagrant',
    String $mySqlProvider               = 'mariadb',
    String $mysqlVersion                = '10.11',
    
    Hash $phpMyAdmin					= {},
    Hash $databases						= {},
    
    Hash $customLampExtensions          = {},
    
    Hash $frontendtools                 = {},
    Hash $npmCredentials,
    Hash $vstools                       = {},
    
    Boolean $forcePhp7Repo              = true,
    
    Hash $ansibleConfig                 = {},
    
    Hash $finalFixes                    = {},
) {
    exec { 'daemon-reload':
        command     => 'systemctl daemon-reload',
        path        => '/bin:/sbin:/usr/bin:/usr/sbin',
        refreshonly => true,
    }
    
	# Maika mu deeba :)
	if ( $subsystems['ruby']['enabled'] ) {
		stage { 'install-dependencies': before => Stage['rvm-install'] }
	} else {
		stage { 'install-dependencies': before => Stage['main'] }
	}
	
	stage { 'after-main': }
    Stage['main'] -> Stage['after-main']
    
    class { 'vs_core::scripts':
        # This Make dependency cycle
        #stage => 'install-dependencies'
    }
    
	class { '::vs_core::dependencies::repos':
        stage           => 'install-dependencies',
    } ->
	class { 'vs_core::dependencies::packages':
        stage           => 'install-dependencies',
        gitUserName     => $gitUserName,
        gitUserEmail    => $gitUserEmail,
        jdkVersion      => "${dependencies['jdkVersion']}",
    }
    
    class { 'vs_core::git_setup':
        stage           => 'after-main',
        gitUserName     => $gitUserName,
        gitUserEmail    => $gitUserEmail,
        gitCredentials  => $gitCredentials,
    }
    
    class { '::vs_core::packages':
        packages        => $packages,
        gitUserName     => $gitUserName,
        gitUserEmail    => $gitUserEmail,
    }
    
    class { '::vs_core::vstools':
        vstools => $vstools,
    }

    class { '::vs_core::frontendtools':
        frontendtools   => $frontendtools,
    }
    
    class { '::vs_devenv::npm_login':
        npmCredentials  => $npmCredentials,
    }
	
	include vs_core::sendmail
	
    class { '::vs_lamp':
        apacheVersion       => $apacheVersion,
        apacheModules       => $apacheModules,
        
        remiRepo            => $remiRepo,
        phpVersion          => $phpVersion,
        phpModules          => $phpModules,
        phpSettings         => $phpSettings,
        phpunit             => $phpunit,
        phpManageRepos      => !$forcePhp7Repo,
        
        mysqllRootPassword  => $mysqllRootPassword,
        mySqlProvider       => $mySqlProvider,
        mysqlVersion        => $mysqlVersion,
        
        phpMyAdmin          => $phpMyAdmin,
        databases           => $databases,
        
        customExtensions    => $customLampExtensions,
        mkCert              => $mkCert,
        useMkCert           => $useMkCert,
    }
    
    class { 'vs_lamp::fix_php_modules':
        stage               => 'after-main',
        removeIniFiles      => $removePhpIniFiles,
    }

    class { '::vs_devenv::php_documentor':
    
    }

	class { '::vs_devenv::subsystems':
        subsystems  => $subsystems,
        hostIp      => "${hostIp}",
    }
    
	if ( $ansibleConfig['enabled'] ) {
	    class { '::vs_devenv::ansible':
	        pathRoles   => $ansibleConfig['pathRoles'],
	        logPath     => $ansibleConfig['logPath'],
	        galaxyRoles => $ansibleConfig['galaxyRoles'],
	    }
	}
	
	class { '::vs_devenv::install_gui':
        guiUrl      => "${guiUrl}",
        guiRoot     => "${guiRoot}",
        require     => Class['vs_lamp::mysql'],
	} ->
	file { "${guiRoot}/var/subsystems-${defaultHost}.json":
		ensure  => file,
		content => stdlib::to_json_pretty( $subsystems ),
	}
    
    exec { "Update_Package_CA_Certificates":
        command => "/bin/dnf -d 0 -e 1 -y update ca-certificates"
    }
    
    class { '::vs_devenv::vhosts':
        hostIp              => "${hostIp}",
        installedProjects   => $installedProjects,
        mkCert              => $mkCert,
        useMkCert           => $useMkCert,
        sslModule           => ( 'ssl' in $apacheModules ),
        dotnetCore          => ( ( 'dotnet' in $subsystems ) and $subsystems['dotnet']['enabled'] ),
        tomcat              => ( $subsystems['tomcat']['enabled'] ),
        python              => ( ( 'wsgi' in $apacheModules ) and $subsystems['python']['enabled'] ),
        ruby                => ( ( 'passenger' in $apacheModules ) and $subsystems['ruby']['enabled'] ),
        
        require             => [
            Class['vs_lamp::install_mod_php'],
            Exec['Update_Package_CA_Certificates']
        ],
    }
    
    class { '::vs_devenv::vhost_gui':
        hostIp      => "${hostIp}",
        defaultHost => "${defaultHost}",
        guiRoot     => "${guiRoot}",
        sslModule   => ( 'ssl' in $apacheModules ),
        
        require     => [
            Class['vs_lamp::install_mod_php'],
            Exec['Update_Package_CA_Certificates']
        ],
    }
    
    exec { "Apply_CA_Trust":
        command => "/usr/bin/update-ca-trust extract",
        require => [
            Class['vs_devenv::vhost_gui'],
            Class['vs_devenv::vhosts'],
        ],
    }
    
    ######################################################################
    # Apply Final Fixes if Needed
    ######################################################################
    if ( $finalFixes['enabled'] ) { 
        class { '::vs_core::dependencies::final_fixes':
            stage       => 'after-main',
            subsystems  => $subsystems,
            finalFixes  => $finalFixes,
        }
    }
    
    #################################
	# Set Bash Aliases
	# 'bashrc' module is too OLD
	#################################
	if false {
    	class { '::bashrc':
    		aliases    => [
    			"composer='XDEBUG_MODE=off \\composer'"
    		],
    		users      => [
    			{
    				'username'			=> 'root',
    				'homedirectory'		=> '/root',
    				'managelocalbashrc'	=> true,
    			},
    			{
    				'username'			=> 'vagrant',
    				'homedirectory'		=> '/home/vagrant',
    				'managelocalbashrc'	=> true,
    			}
    		]
    	}
    }
    
    ####################################
    # Monitoring Sript to Check Exists
    ####################################
    File { 'monitoring.sh':
        path    => "/usr/local/bin/monitoring.sh",
        owner   => root,
        group   => root,
        mode    => '0777',
        content => template( 'vs_devenv/monitoring.sh.erb' ),
    }
}
